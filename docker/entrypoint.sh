#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Container Entrypoint (no systemd required)
# Initializes persistent user home config (including /etc/skel), restores
# shadow hash if present, configures Dummy Audio, supervises xRDP/VNC/noVNC,
# and writes /run/dvc-init-done once initialization completes.
# ==============================================================================
set -euo pipefail

# Clear readiness marker at startup so host waits for fresh initialization
rm -f /run/dvc-init-done

DVC_USER="${DVC_USER:-dvcuser}"
DVC_DESKTOP_UI="${DVC_DESKTOP_UI:-lxde}"
DVC_CONN_MODE="${DVC_CONN_MODE:-xrdp}"
DVC_VNC_RES="${DVC_VNC_RES:-1280x720}"
DVC_WEB_TLS="${DVC_WEB_TLS:-false}"
DVC_INSTALL_FIREFOX="${DVC_INSTALL_FIREFOX:-true}"
DVC_ENABLE_DUMMY_AUDIO="${DVC_ENABLE_DUMMY_AUDIO:-true}"

USER_HOME="$(getent passwd "${DVC_USER}" | cut -d: -f6)"
USER_UID="$(id -u "${DVC_USER}")"
USER_GID="$(id -g "${DVC_USER}")"

desktop_exec_cmd() {
    case "${DVC_DESKTOP_UI}" in
        openbox) echo "openbox-session" ;;
        lxde)    echo "startlxde" ;;
        xfce4)   echo "startxfce4" ;;
        *)       echo "startlxde" ;;
    esac
}

DESKTOP_CMD="$(desktop_exec_cmd)"

# Ensure home volume exists, populate /etc/skel on fresh mounts, and fix ownership
install -d -m 0755 -o "${USER_UID}" -g "${USER_GID}" "${USER_HOME}"
if [[ ! -f "${USER_HOME}/.bashrc" && -d /etc/skel ]]; then
    cp -rn /etc/skel/. "${USER_HOME}/" 2>/dev/null || true
    chown -R "${USER_UID}:${USER_GID}" "${USER_HOME}"
else
    chown "${USER_UID}:${USER_GID}" "${USER_HOME}"
fi

# Restore previously persisted salted shadow hash across container recreates
if [[ -s /var/lib/dvc-fast/shadow.hash ]]; then
    saved_hash="$(head -n 1 /var/lib/dvc-fast/shadow.hash)"
    if [[ -n "${saved_hash}" ]]; then
        usermod -p "${saved_hash}" "${DVC_USER}" || true
    fi
fi

# Install flock-guarded Dummy Audio helper script inside container
if [[ "${DVC_ENABLE_DUMMY_AUDIO}" == "true" ]]; then
    cat > /opt/dvc-fast/libexec/init-dummy-audio.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
command -v pactl >/dev/null 2>&1 || exit 0
if command -v flock >/dev/null 2>&1; then
    LOCK_DIR="${XDG_RUNTIME_DIR:-/tmp}"
    [[ -d "${LOCK_DIR}" && -w "${LOCK_DIR}" ]] || LOCK_DIR="/tmp"
    exec 9>"${LOCK_DIR}/dvc-dummy-audio-$(id -u).lock"
    flock -n 9 || exit 0
fi
if ! pactl info >/dev/null 2>&1; then
    command -v pulseaudio >/dev/null 2>&1 && pulseaudio --start --exit-idle-time=-1 >/dev/null 2>&1 || true
    sleep 1
fi
if pactl info >/dev/null 2>&1; then
    SINKS="$(pactl list short sinks 2>/dev/null || true)"
    if [[ "${SINKS}" != *"dvc_dummy_sink"* ]]; then
        pactl load-module module-null-sink \
            sink_name=dvc_dummy_sink \
            sink_properties=device.description="DVC_Virtual_Audio" >/dev/null 2>&1 || true
    fi
    pactl set-default-sink dvc_dummy_sink >/dev/null 2>&1 || true
fi
EOF
    chmod 755 /opt/dvc-fast/libexec/init-dummy-audio.sh
fi

# Prepare Openbox config if selected and not yet present in mounted home volume
if [[ "${DVC_DESKTOP_UI}" == "openbox" ]]; then
    install -d -m 0755 "${USER_HOME}/.config/openbox" "${USER_HOME}/.config/tint2"
    if [[ ! -f "${USER_HOME}/.config/openbox/autostart" ]]; then
        cat > "${USER_HOME}/.config/openbox/autostart" <<'EOF'
xset s off -dpms s noblank >/dev/null 2>&1 || true
xsetroot -solid "#1e222a" >/dev/null 2>&1 || true
if [ -x /opt/dvc-fast/libexec/init-dummy-audio.sh ]; then
    /opt/dvc-fast/libexec/init-dummy-audio.sh >/dev/null 2>&1 &
fi
tint2 >/dev/null 2>&1 &
EOF
        chmod 755 "${USER_HOME}/.config/openbox/autostart"
    fi
    if [[ ! -f "${USER_HOME}/.config/openbox/menu.xml" ]]; then
        ff_item=""
        if [[ "${DVC_INSTALL_FIREFOX}" == "true" ]]; then
            ff_cmd="firefox"
            command -v firefox >/dev/null 2>&1 || ff_cmd="firefox-esr"
            ff_item="    <item label=\"Firefox 瀏覽器\"><action name=\"Execute\"><command>${ff_cmd}</command></action></item>"
        fi
        cat > "${USER_HOME}/.config/openbox/menu.xml" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<openbox_menu xmlns="http://openbox.org/3.4/menu">
  <menu id="root-menu" label="DVC-Fast">
${ff_item}
    <item label="終端機 (LXTerminal)"><action name="Execute"><command>lxterminal</command></action></item>
    <item label="檔案管理員 (PCManFM)"><action name="Execute"><command>pcmanfm</command></action></item>
    <separator />
    <item label="重新載入設定"><action name="Reconfigure" /></item>
    <item label="登出桌面"><action name="Exit"><prompt>yes</prompt></action></item>
  </menu>
</openbox_menu>
EOF
    fi
    if [[ ! -f "${USER_HOME}/.config/tint2/tint2rc" ]]; then
        cat > "${USER_HOME}/.config/tint2/tint2rc" <<'EOF'
rounded = 0
border_width = 0
background_color = #14171d 95
border_color = #2b303b 100
rounded = 2
border_width = 0
background_color = #2d3340 100
border_color = #4c566a 100
rounded = 2
border_width = 0
background_color = #3b82f6 100
border_color = #60a5fa 100
panel_items = T S C
panel_size = 100% 30
panel_padding = 6 2 6
panel_background_id = 1
panel_position = bottom center horizontal
panel_layer = top
taskbar_mode = single_desktop
task_icon = 1
task_text = 1
task_maximum_size = 180 26
task_font = Sans 9
task_font_color = #e5e9f0 100
task_background_id = 2
task_active_background_id = 3
time1_format = %H:%M
time1_font = Sans Bold 9
clock_font_color = #eceff4 100
EOF
    fi
    chown -R "${USER_UID}:${USER_GID}" "${USER_HOME}/.config"
fi

# Always ensure ~/.xsession matches selected UI and preserves valid XDG_RUNTIME_DIR
cat > "${USER_HOME}/.xsession" <<EOF
#!/bin/sh
unset DBUS_SESSION_BUS_ADDRESS
if [ -n "\${XDG_RUNTIME_DIR:-}" ] && { [ ! -d "\${XDG_RUNTIME_DIR}" ] || [ ! -w "\${XDG_RUNTIME_DIR}" ]; }; then
    unset XDG_RUNTIME_DIR
fi
xset s off -dpms s noblank >/dev/null 2>&1 || true
if [ -x /opt/dvc-fast/libexec/init-dummy-audio.sh ]; then
    /opt/dvc-fast/libexec/init-dummy-audio.sh >/dev/null 2>&1 &
fi
exec ${DESKTOP_CMD}
EOF
chmod 755 "${USER_HOME}/.xsession"
chown "${USER_UID}:${USER_GID}" "${USER_HOME}/.xsession"

# Start system D-Bus daemon cleanly (needed by desktop environments and xRDP)
mkdir -p /run/dbus
rm -f /run/dbus/pid
dbus-daemon --system --fork >/dev/null 2>&1 || true

# Ensure VNC modes have an initial locked random password before host injects the real one
ensure_initial_vnc_passwd() {
    if [[ ! -s "${USER_HOME}/.vnc/passwd" ]]; then
        local init_pw
        init_pw="$(openssl rand -hex 8)"
        printf '%s:%s\n' "${DVC_USER}" "${init_pw}" | /usr/local/bin/dvc-set-password.sh
    fi
}

PIDS=()
cleanup() {
    local p
    for p in "${PIDS[@]}"; do
        kill "${p}" 2>/dev/null || true
    done
    wait 2>/dev/null || true
}
trap cleanup SIGTERM SIGINT EXIT

start_vnc_stack() {
    local vnc_bind="$1"
    ensure_initial_vnc_passwd

    rm -f /tmp/.X1-lock /tmp/.X11-unix/X1

    su - "${DVC_USER}" -s /bin/bash -c "
        Xtigervnc :1 \
            -desktop 'DVC-Fast' \
            -interface '${vnc_bind}' \
            -rfbport 5901 \
            -rfbauth '${USER_HOME}/.vnc/passwd' \
            -SecurityTypes VncAuth \
            -geometry '${DVC_VNC_RES}' \
            -depth 24 \
            -AlwaysShared \
            -AcceptSetDesktopSize=1 \
            -pn
    " &
    local xvnc_pid=$!
    PIDS+=("${xvnc_pid}")

    local i=0
    while [[ ! -S /tmp/.X11-unix/X1 ]]; do
        if ! kill -0 "${xvnc_pid}" 2>/dev/null; then
            echo "[ERR] Xtigervnc failed to start inside container." >&2
            exit 1
        fi
        i=$((i + 1))
        (( i > 50 )) && { echo "[ERR] X11 socket timeout." >&2; exit 1; }
        sleep 0.3
    done

    su - "${DVC_USER}" -s /bin/bash -c "
        export DISPLAY=:1
        unset DBUS_SESSION_BUS_ADDRESS || true
        xset s off -dpms s noblank >/dev/null 2>&1 || true
        if [ -x /opt/dvc-fast/libexec/init-dummy-audio.sh ]; then
            /opt/dvc-fast/libexec/init-dummy-audio.sh >/dev/null 2>&1 &
        fi
        exec dbus-run-session -- '${DESKTOP_CMD}'
    " &
    PIDS+=("$!")
}

case "${DVC_CONN_MODE}" in
    xrdp)
        mkdir -p /run/xrdp /var/run/xrdp
        chown xrdp:xrdp /run/xrdp /var/run/xrdp 2>/dev/null || true
        rm -f /run/xrdp/xrdp.pid /run/xrdp/xrdp-sesman.pid /run/xrdp/*.pid

        /usr/sbin/xrdp-sesman --nodaemon &
        PIDS+=("$!")
        sleep 1
        /usr/sbin/xrdp --nodaemon &
        PIDS+=("$!")
        ;;
    vnc)
        start_vnc_stack "0.0.0.0"
        ;;
    web)
        start_vnc_stack "127.0.0.1"

        ws_args=(--web=/opt/dvc-fast/novnc-web)
        if [[ "${DVC_WEB_TLS}" == "true" ]]; then
            ws_args+=(--cert=/etc/dvc-fast/certs/server.crt --key=/etc/dvc-fast/certs/server.key --ssl-only)
        fi
        websockify "${ws_args[@]}" 0.0.0.0:6080 127.0.0.1:5901 &
        PIDS+=("$!")
        ;;
    *)
        echo "[ERR] Unknown DVC_CONN_MODE: ${DVC_CONN_MODE}" >&2
        exit 1
        ;;
esac

# Signal host that initialization (shadow restore & initial VNC passwd) has completed
touch /run/dvc-init-done

wait -n "${PIDS[@]}"
