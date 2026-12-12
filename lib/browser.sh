#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: browser.sh
# Installs native .deb Mozilla Firefox (blocking Ubuntu Snap transition pkg)
# and applies lightweight remote-desktop friendly browser policies.
# ==============================================================================

if [[ -n "${_DVC_BROWSER_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_BROWSER_LOADED=1

block_ubuntu_snap_firefox() {
    if [[ "${HOST_OS_ID}" == "ubuntu" ]]; then
        install -d -m 0755 /etc/apt/preferences.d
        cat > /etc/apt/preferences.d/dvc-block-snap-firefox <<'EOF'
Package: firefox*
Pin: release o=Ubuntu
Pin-Priority: -1
EOF
    fi
}

setup_firefox_policies() {
    # Enterprise policy disables GPU acceleration (prevents xRDP/VNC blank screen)
    # and suppresses disruptive first-run / telemetry prompts on headless VPS.
    local policy_dir="/etc/firefox/policies"
    install -d -m 0755 "${policy_dir}"
    cat > "${policy_dir}/policies.json" <<'EOF'
{
  "policies": {
    "DisableTelemetry": true,
    "DisableFirefoxStudies": true,
    "DisablePocket": true,
    "DontCheckDefaultBrowser": true,
    "HardwareAcceleration": false,
    "NoDefaultBookmarks": false,
    "OverrideFirstRunPage": "",
    "OverridePostUpdatePage": "",
    "Preferences": {
      "browser.tabs.unloadOnLowMemory": {
        "Value": false,
        "Status": "default"
      },
      "layers.acceleration.disabled": {
        "Value": true,
        "Status": "default"
      },
      "gfx.webrender.software": {
        "Value": true,
        "Status": "default"
      }
    }
  }
}
EOF
    chmod 644 "${policy_dir}/policies.json"
}

setup_browser() {
    local install_firefox="${1:-true}"

    log_step "設定瀏覽器環境（原生 .deb Firefox：${install_firefox}）"

    # Always block Ubuntu Snap Firefox transition package so desktop pkgs never pull it in
    block_ubuntu_snap_firefox

    if [[ "${install_firefox}" != "true" ]]; then
        log_ok "已依設定略過 Firefox 安裝（Ubuntu 下亦已封鎖 Snap Firefox 過渡套件）。"
        return 0
    fi

    apt_update_once
    apt-get install "${APT_OPTS[@]}" wget ca-certificates gnupg

    # Remove pre-existing Snap Firefox if present
    if command -v snap >/dev/null 2>&1 && snap list firefox >/dev/null 2>&1; then
        log_info "偵測到系統原有 Snap 版 Firefox，正在移除..."
        snap remove firefox || true
    fi

    # Configure Mozilla official APT repository for native .deb Firefox
    local mozilla_ok=false
    install -d -m 0755 /etc/apt/keyrings
    if wget -q --timeout=20 https://packages.mozilla.org/apt/repo-signing-key.gpg \
        -O /etc/apt/keyrings/packages.mozilla.org.asc; then
        chmod 644 /etc/apt/keyrings/packages.mozilla.org.asc
        printf 'deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main\n' \
            > /etc/apt/sources.list.d/mozilla.list
        cat > /etc/apt/preferences.d/mozilla <<'EOF'
Package: *
Pin: origin packages.mozilla.org
Pin-Priority: 1000
EOF
        if apt-get update -y; then
            _DVC_APT_UPDATED=1
            if apt-get install "${APT_OPTS[@]}" firefox firefox-l10n-zh-tw; then
                mozilla_ok=true
            fi
        fi
    fi

    if [[ "${mozilla_ok}" != "true" ]]; then
        if [[ "${HOST_OS_ID}" != "ubuntu" ]]; then
            log_warn "Mozilla 官方套件庫安裝失敗，嘗試改用發行版原生 firefox-esr..."
            rm -f /etc/apt/sources.list.d/mozilla.list /etc/apt/preferences.d/mozilla
            apt-get update -y
            apt-get install "${APT_OPTS[@]}" firefox-esr firefox-esr-l10n-zh-tw
        else
            die "無法從 Mozilla 官方 APT 套件庫安裝原生 .deb 版 Firefox，請檢查 VPS 對外網路連線。"
        fi
    fi

    setup_firefox_policies
    log_ok "原生 .deb 版繁體中文 Firefox 安裝並完成遠端桌面效能調校。"
}
