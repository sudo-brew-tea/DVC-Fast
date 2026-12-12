#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: conn_vnc.sh
# Configures TigerVNC using a clean, version-independent Xtigervnc session
# wrapper managed by systemd.
# ==============================================================================

if [[ -n "${_DVC_CONN_VNC_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_CONN_VNC_LOADED=1

set_vnc_user_password() {
    local username="$1"
    local password="$2"
    local user_home user_group
    user_home="$(get_user_home "${username}")"
    user_group="$(get_user_group "${username}")"

    local vncpasswd_bin=""
    if command -v tigervncpasswd >/dev/null 2>&1; then
        vncpasswd_bin="tigervncpasswd"
    elif command -v vncpasswd >/dev/null 2>&1; then
        vncpasswd_bin="vncpasswd"
    else
        die "找不到 tigervncpasswd / vncpasswd 指令。"
    fi

    install -d -m 0700 -o "${username}" -g "${user_group}" "${user_home}/.vnc"
    # VncAuth uses up to 8 characters; pass via stdin to avoid ps exposure
    printf '%s\n' "${password}" | "${vncpasswd_bin}" -f > "${user_home}/.vnc/passwd"
    chmod 600 "${user_home}/.vnc/passwd"
    chown "${username}:${user_group}" "${user_home}/.vnc/passwd"
}

install_vnc_session_wrapper() {
    install -d -m 0755 "${DVC_INSTALL_DIR}/libexec"
    cat > "${DVC_INSTALL_DIR}/libexec/vnc-session.sh" <<'EOF'
#!/usr/bin/env bash
# Version-independent Xtigervnc + Desktop Session supervisor for systemd
set -euo pipefail

DISPLAY_NUM="${DVC_DISPLAY_NUM:-1}"
BIND_ADDR="${DVC_VNC_BIND:-127.0.0.1}"
VNC_PORT="${DVC_VNC_PORT:-5901}"
VNC_RES="${DVC_VNC_RES:-1280x720}"
DESKTOP_CMD="${DVC_DESKTOP_CMD:-startlxde}"
PASSWD_FILE="${HOME}/.vnc/passwd"

if [[ ! -r "${PASSWD_FILE}" ]]; then
    echo "[ERR] 找不到 VNC 密碼檔：${PASSWD_FILE}" >&2
    exit 1
fi

# Clean stale lock files if no live Xtigervnc owns this display
if ! pgrep -u "$(id -u)" -f "Xtigervnc :${DISPLAY_NUM}" >/dev/null 2>&1; then
    rm -f "/tmp/.X${DISPLAY_NUM}-lock" "/tmp/.X11-unix/X${DISPLAY_NUM}"
fi

XVNC_PID=""
SESSION_PID=""

cleanup() {
    if [[ -n "${SESSION_PID}" ]] && kill -0 "${SESSION_PID}" 2>/dev/null; then
        kill "${SESSION_PID}" 2>/dev/null || true
    fi
    if [[ -n "${XVNC_PID}" ]] && kill -0 "${XVNC_PID}" 2>/dev/null; then
        kill "${XVNC_PID}" 2>/dev/null || true
    fi
    wait 2>/dev/null || true
}
trap cleanup SIGTERM SIGINT EXIT

Xtigervnc ":${DISPLAY_NUM}" \
    -desktop "DVC-Fast" \
    -interface "${BIND_ADDR}" \
    -rfbport "${VNC_PORT}" \
    -rfbauth "${PASSWD_FILE}" \
    -SecurityTypes VncAuth \
    -geometry "${VNC_RES}" \
    -depth 24 \
    -AlwaysShared \
    -AcceptSetDesktopSize=1 \
    -pn &
XVNC_PID=$!

# Wait for X11 socket readiness
i=0
while [[ ! -S "/tmp/.X11-unix/X${DISPLAY_NUM}" ]]; do
    if ! kill -0 "${XVNC_PID}" 2>/dev/null; then
        echo "[ERR] Xtigervnc 啟動失敗。" >&2
        exit 1
    fi
    i=$((i + 1))
    if (( i > 50 )); then
        echo "[ERR] 等待 X11 Socket 逾時。" >&2
        exit 1
    fi
    sleep 0.3
done

export DISPLAY=":${DISPLAY_NUM}"
unset DBUS_SESSION_BUS_ADDRESS || true
xset s off -dpms s noblank >/dev/null 2>&1 || true

if [[ -x "/opt/dvc-fast/libexec/init-dummy-audio.sh" ]]; then
    "/opt/dvc-fast/libexec/init-dummy-audio.sh" >/dev/null 2>&1 &
fi

# Launch desktop environment in its own D-Bus session
dbus-run-session -- "${DESKTOP_CMD}" &
SESSION_PID=$!

# Wait for either Xtigervnc or the desktop session to exit
wait -n "${XVNC_PID}" "${SESSION_PID}" 2>/dev/null || wait "${XVNC_PID}"
EOF
    chmod 755 "${DVC_INSTALL_DIR}/libexec/vnc-session.sh"
}

# Reusable backend setup for both standalone VNC mode and Web (noVNC) mode
setup_vnc_backend() {
    local bind_addr="$1"
    local port="$2"
    local resolution="$3"
    local ui="$4"
    local username="$5"
    local password="$6"

    apt_update_once
    apt-get install "${APT_OPTS[@]}" tigervnc-standalone-server tigervnc-common

    set_vnc_user_password "${username}" "${password}"
    install_vnc_session_wrapper

    local desktop_cmd user_home user_group
    desktop_cmd="$(get_desktop_exec_cmd "${ui}")"
    user_home="$(get_user_home "${username}")"
    user_group="$(get_user_group "${username}")"

    # Restart=always ensures normal desktop Logout automatically spawns a fresh session
    cat > /etc/systemd/system/dvc-vnc.service <<EOF
[Unit]
Description=DVC-Fast TigerVNC Desktop Session (${ui})
After=network-online.target
Wants=network-online.target
StartLimitIntervalSec=60
StartLimitBurst=10

[Service]
Type=simple
User=${username}
Group=${user_group}
WorkingDirectory=${user_home}
Environment=HOME=${user_home}
Environment=USER=${username}
Environment=DVC_DISPLAY_NUM=1
Environment=DVC_VNC_BIND=${bind_addr}
Environment=DVC_VNC_PORT=${port}
Environment=DVC_VNC_RES=${resolution}
Environment=DVC_DESKTOP_CMD=${desktop_cmd}
ExecStart=${DVC_INSTALL_DIR}/libexec/vnc-session.sh
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable dvc-vnc.service >/dev/null 2>&1
    systemctl restart dvc-vnc.service
}

setup_conn_vnc() {
    local bind_addr="$1"
    local port="$2"
    local resolution="$3"
    local ui="$4"
    local username="$5"
    local password="$6"

    log_step "配置 TigerVNC 遠端桌面服務 (${bind_addr}:${port})"

    # Stop conflicting services if switching from xRDP or Web mode
    local old_unit
    for old_unit in xrdp.service xrdp-sesman.service dvc-novnc.service; do
        if unit_exists "${old_unit}"; then
            systemctl disable --now "${old_unit}" >/dev/null 2>&1 || true
        fi
    done

    setup_vnc_backend "${bind_addr}" "${port}" "${resolution}" "${ui}" "${username}" "${password}"
    log_ok "TigerVNC 服務 (dvc-vnc.service) 已於 ${bind_addr}:${port} 啟動完成。"
}
