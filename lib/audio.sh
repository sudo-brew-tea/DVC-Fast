#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: audio.sh
# Configures a virtual Dummy Audio Sink for headless VPS environments.
# Compatible with both PulseAudio and PipeWire-Pulse without APT conflicts,
# using flock to prevent concurrent duplicate invocations on session startup.
# ==============================================================================

if [[ -n "${_DVC_AUDIO_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_AUDIO_LOADED=1

setup_dummy_audio() {
    local enabled="${1:-true}"
    local username="$2"

    if [[ "${enabled}" != "true" ]]; then
        log_info "已依設定略過虛擬音訊裝置配置。"
        return 0
    fi

    log_step "設定無音效卡虛擬音訊裝置 (Dummy Audio)"

    apt_update_once

    # Avoid fighting pipewire-pulse on newer systems
    if dpkg -s pipewire-pulse >/dev/null 2>&1; then
        log_info "偵測到系統已安裝 pipewire-pulse，補齊 pulseaudio-utils 工具..."
        apt-get install "${APT_OPTS[@]}" pulseaudio-utils
    else
        log_info "安裝輕量 PulseAudio 與工具套件..."
        apt-get install "${APT_OPTS[@]}" pulseaudio pulseaudio-utils
    fi

    local user_home user_group
    user_home="$(get_user_home "${username}")"
    user_group="$(get_user_group "${username}")"

    # Install a flock-guarded helper so multiple autostart hooks never race
    install -d -m 0755 "${DVC_INSTALL_DIR}/libexec"
    cat > "${DVC_INSTALL_DIR}/libexec/init-dummy-audio.sh" <<'EOF'
#!/usr/bin/env bash
# Ensures a single virtual audio sink exists in headless remote desktop sessions
set -euo pipefail

if ! command -v pactl >/dev/null 2>&1; then
    exit 0
fi

# Prevent concurrent duplicate executions from xsession / autostart / vnc-session
if command -v flock >/dev/null 2>&1; then
    LOCK_DIR="${XDG_RUNTIME_DIR:-/tmp}"
    [[ -d "${LOCK_DIR}" && -w "${LOCK_DIR}" ]] || LOCK_DIR="/tmp"
    exec 9>"${LOCK_DIR}/dvc-dummy-audio-$(id -u).lock"
    flock -n 9 || exit 0
fi

# Start pulseaudio daemon only if neither pulseaudio nor pipewire-pulse responds
if ! pactl info >/dev/null 2>&1; then
    if command -v pulseaudio >/dev/null 2>&1; then
        pulseaudio --start --exit-idle-time=-1 >/dev/null 2>&1 || true
        sleep 1
    fi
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
    chmod 755 "${DVC_INSTALL_DIR}/libexec/init-dummy-audio.sh"

    # Register XDG autostart entry for desktop sessions
    local autostart_dir="${user_home}/.config/autostart"
    install -d -m 0755 "${autostart_dir}"
    cat > "${autostart_dir}/dvc-dummy-audio.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=DVC Virtual Audio Sink
Comment=Initialize virtual audio sink for headless VPS
Exec=${DVC_INSTALL_DIR}/libexec/init-dummy-audio.sh
Hidden=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF
    chown -R "${username}:${user_group}" "${user_home}/.config"

    log_ok "虛擬音訊 (Dummy Audio) 已配置完成。"
}
