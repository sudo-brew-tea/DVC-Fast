#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: desktop.sh
# Installs and configures Openbox (minimal), LXDE (lightweight), or XFCE4 (full),
# applies Polkit fixes, and disables unnecessary desktop services on VPS hosts.
# ==============================================================================

if [[ -n "${_DVC_DESKTOP_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_DESKTOP_LOADED=1

get_desktop_exec_cmd() {
    case "${1:-lxde}" in
        openbox) echo "openbox-session" ;;
        lxde)    echo "startlxde" ;;
        xfce4)   echo "startxfce4" ;;
        *)       die "不支援的桌面 UI：${1:-}" ;;
    esac
}

configure_openbox_user_env() {
    local username="$1"
    local user_home="$2"
    local install_firefox="${3:-true}"
    local user_group
    user_group="$(get_user_group "${username}")"

    local ob_dir="${user_home}/.config/openbox"
    local tint_dir="${user_home}/.config/tint2"
    install -d -m 0755 "${ob_dir}" "${tint_dir}"

    cat > "${ob_dir}/autostart" <<EOF
# DVC-Fast Openbox autostart
xset s off -dpms s noblank >/dev/null 2>&1 || true
xsetroot -solid "#1e222a" >/dev/null 2>&1 || true
if [ -x "${DVC_INSTALL_DIR}/libexec/init-dummy-audio.sh" ]; then
    "${DVC_INSTALL_DIR}/libexec/init-dummy-audio.sh" >/dev/null 2>&1 &
fi
tint2 >/dev/null 2>&1 &
EOF
    chmod 755 "${ob_dir}/autostart"

    local browser_item=""
    if [[ "${install_firefox}" == "true" ]]; then
        local ff_cmd="firefox"
        if ! command -v firefox >/dev/null 2>&1 && command -v firefox-esr >/dev/null 2>&1; then
            ff_cmd="firefox-esr"
        fi
        browser_item="    <item label=\"Firefox 瀏覽器\">
      <action name=\"Execute\"><command>${ff_cmd}</command></action>
    </item>"
    fi

    cat > "${ob_dir}/menu.xml" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<openbox_menu xmlns="http://openbox.org/3.4/menu">
  <menu id="root-menu" label="DVC-Fast">
${browser_item}
    <item label="終端機 (LXTerminal)">
      <action name="Execute"><command>lxterminal</command></action>
    </item>
    <item label="檔案管理員 (PCManFM)">
      <action name="Execute"><command>pcmanfm</command></action>
    </item>
    <separator />
    <item label="重新載入設定 (Reconfigure)">
      <action name="Reconfigure" />
    </item>
    <item label="登出桌面 (Logout)">
      <action name="Exit"><prompt>yes</prompt></action>
    </item>
  </menu>
</openbox_menu>
EOF

    cat > "${tint_dir}/tint2rc" <<'EOF'
# DVC-Fast minimal dark tint2 taskbar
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
panel_margin = 0 0
panel_padding = 6 2 6
panel_background_id = 1
panel_position = bottom center horizontal
panel_layer = top
panel_window_name = tint2

taskbar_mode = single_desktop
taskbar_padding = 2 2 4
taskbar_background_id = 0
taskbar_active_background_id = 0

task_icon = 1
task_text = 1
task_centered = 0
task_maximum_size = 180 26
task_padding = 6 2 4
task_font = Sans 9
task_font_color = #e5e9f0 100
task_background_id = 2
task_active_background_id = 3

systray_padding = 4 2 4
systray_background_id = 0

time1_format = %H:%M
time1_font = Sans Bold 9
clock_font_color = #eceff4 100
clock_padding = 8 2
clock_background_id = 0
EOF

    chown -R "${username}:${user_group}" "${user_home}/.config"
}

write_user_xsession() {
    local ui="$1"
    local username="$2"
    local user_home="$3"
    local user_group desktop_cmd
    user_group="$(get_user_group "${username}")"
    desktop_cmd="$(get_desktop_exec_cmd "${ui}")"

    # Preserve valid user-owned XDG_RUNTIME_DIR so PipeWire-Pulse sockets remain reachable
    cat > "${user_home}/.xsession" <<EOF
#!/bin/sh
unset DBUS_SESSION_BUS_ADDRESS
if [ -n "\${XDG_RUNTIME_DIR:-}" ] && { [ ! -d "\${XDG_RUNTIME_DIR}" ] || [ ! -w "\${XDG_RUNTIME_DIR}" ]; }; then
    unset XDG_RUNTIME_DIR
fi
xset s off -dpms s noblank >/dev/null 2>&1 || true
if [ -x "${DVC_INSTALL_DIR}/libexec/init-dummy-audio.sh" ]; then
    "${DVC_INSTALL_DIR}/libexec/init-dummy-audio.sh" >/dev/null 2>&1 &
fi
exec ${desktop_cmd}
EOF
    chmod 755 "${user_home}/.xsession"
    chown "${username}:${user_group}" "${user_home}/.xsession"
}

apply_polkit_colord_fix() {
    # Suppress "Authentication is required to create a color managed device"
    # popup under xRDP on both legacy Polkit (.pkla) and modern Polkitd (.rules).
    if [[ -d /etc/polkit-1/localauthority/50-local.d ]] || [[ -d /etc/polkit-1/localauthority ]]; then
        install -d -m 0755 /etc/polkit-1/localauthority/50-local.d
        cat > /etc/polkit-1/localauthority/50-local.d/45-dvc-allow-colord.pkla <<'EOF'
[Allow Colord all Users]
Identity=unix-user:*
Action=org.freedesktop.color-manager.create-device;org.freedesktop.color-manager.create-profile;org.freedesktop.color-manager.delete-device;org.freedesktop.color-manager.delete-profile;org.freedesktop.color-manager.modify-device;org.freedesktop.color-manager.modify-profile
ResultAny=no
ResultInactive=no
ResultActive=yes
EOF
    fi

    if [[ -d /etc/polkit-1/rules.d ]]; then
        cat > /etc/polkit-1/rules.d/45-dvc-allow-colord.rules <<'EOF'
polkit.addRule(function(action, subject) {
    if (action.id == "org.freedesktop.color-manager.create-device" ||
        action.id == "org.freedesktop.color-manager.create-profile" ||
        action.id == "org.freedesktop.color-manager.delete-device" ||
        action.id == "org.freedesktop.color-manager.delete-profile" ||
        action.id == "org.freedesktop.color-manager.modify-device" ||
        action.id == "org.freedesktop.color-manager.modify-profile") {
        return polkit.Result.YES;
    }
});
EOF
    fi
}

disable_vps_bloat_services() {
    log_info "停用桌面相依套件在雲端 VPS 上連帶裝入的無用常駐服務..."

    local bloat_units=(
        lightdm.service
        gdm3.service
        sddm.service
        cups.service
        cups-browsed.service
        cups.socket
        cups.path
        avahi-daemon.service
        avahi-daemon.socket
        bluetooth.service
        wpa_supplicant.service
        whoopsie.path
        power-profiles-daemon.service
        ModemManager.service
    )

    local u
    for u in "${bloat_units[@]}"; do
        if unit_exists "${u}"; then
            systemctl disable --now "${u}" >/dev/null 2>&1 || true
        fi
    done

    # CRITICAL: Never run `disable --now` on NetworkManager over remote SSH!
    local nm_u
    for nm_u in NetworkManager.service NetworkManager-wait-online.service; do
        if unit_exists "${nm_u}"; then
            systemctl disable "${nm_u}" >/dev/null 2>&1 || true
        fi
    done
}

setup_desktop_ui() {
    local ui="$1"
    local username="$2"
    local install_firefox="${3:-true}"

    log_step "安裝圖形桌面 UI [${ui}] 與中文字型"

    apt_update_once

    local common_pkgs=(
        dbus-x11
        x11-xserver-utils
        fonts-noto-cjk
        ca-certificates
    )

    local ui_pkgs=()
    case "${ui}" in
        openbox)
            ui_pkgs=(openbox tint2 pcmanfm lxterminal adwaita-icon-theme)
            ;;
        lxde)
            ui_pkgs=(lxde-core lxterminal)
            ;;
        xfce4)
            ui_pkgs=(xfce4 xfce4-terminal)
            ;;
        *)
            die "未知的桌面 UI：${ui}"
            ;;
    esac

    apt-get install "${APT_OPTS[@]}" "${common_pkgs[@]}" "${ui_pkgs[@]}"

    # Remove screen lockers that freeze headless RDP/VNC sessions
    if [[ "${ui}" == "xfce4" ]]; then
        apt-get remove -y light-locker xfce4-screensaver >/dev/null 2>&1 || true
    fi

    local user_home
    user_home="$(get_user_home "${username}")"

    if [[ "${ui}" == "openbox" ]]; then
        configure_openbox_user_env "${username}" "${user_home}" "${install_firefox}"
    fi

    write_user_xsession "${ui}" "${username}" "${user_home}"
    apply_polkit_colord_fix
    disable_vps_bloat_services

    log_ok "圖形桌面 [${ui}] 與基礎環境配置完成。"
}
