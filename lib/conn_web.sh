#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: conn_web.sh
# Configures browser-based remote desktop via TigerVNC (localhost-only) +
# noVNC + websockify with optional auto-generated self-signed HTTPS/TLS.
# ==============================================================================

if [[ -n "${_DVC_CONN_WEB_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_CONN_WEB_LOADED=1

generate_web_tls_cert() {
    local cert_dir="$1"
    install -d -m 0700 "${cert_dir}"

    local cert_file="${cert_dir}/server.crt"
    local key_file="${cert_dir}/server.key"

    if [[ -s "${cert_file}" && -s "${key_file}" ]]; then
        log_info "沿用既有 TLS 憑證：${cert_file}"
        return 0
    fi

    local pub_ip san_list
    pub_ip="$(get_public_ip)"
    san_list="DNS:localhost,IP:127.0.0.1"
    if [[ "${pub_ip}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
        san_list="${san_list},IP:${pub_ip}"
    fi

    log_info "正在產生自簽 HTTPS/TLS 憑證 (${san_list})..."
    openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
        -subj "/CN=dvc-fast" \
        -addext "subjectAltName=${san_list}" \
        -keyout "${key_file}" \
        -out "${cert_file}" >/dev/null 2>&1

    chmod 600 "${key_file}"
    chmod 644 "${cert_file}"
    log_ok "自簽 TLS 憑證已建立於 ${cert_dir}。"
}

prepare_novnc_webroot() {
    local webroot="${DVC_INSTALL_DIR}/novnc-web"
    rm -rf "${webroot}"
    install -d -m 0755 "${webroot}"

    # Symlink all static noVNC assets cleanly from Debian/Ubuntu package dir
    local item
    for item in /usr/share/novnc/*; do
        [[ -e "${item}" ]] || continue
        ln -s "${item}" "${webroot}/$(basename "${item}")"
    done

    # Add friendly landing page that auto-connects with dynamic remote resizing
    rm -f "${webroot}/index.html"
    cat > "${webroot}/index.html" <<'EOF'
<!DOCTYPE html>
<html lang="zh-Hant">
<head>
  <meta charset="utf-8" />
  <meta http-equiv="refresh" content="0; url=vnc.html?autoconnect=true&amp;resize=remote&amp;reconnect=true&amp;reconnect_delay=2000" />
  <title>DVC-Fast Web Desktop</title>
</head>
<body style="background:#14171d;color:#eceff4;font-family:sans-serif;padding:2rem;">
  <p>正在前往 DVC-Fast 瀏覽器遠端桌面... 若未自動跳轉請點擊 <a style="color:#60a5fa;" href="vnc.html?autoconnect=true&amp;resize=remote&amp;reconnect=true&amp;reconnect_delay=2000">進入桌面</a>。</p>
</body>
</html>
EOF
}

setup_conn_web() {
    local bind_addr="$1"
    local web_port="$2"
    local vnc_internal_port="$3"
    local web_tls="$4"
    local resolution="$5"
    local ui="$6"
    local username="$7"
    local password="$8"

    log_step "配置瀏覽器端遠端桌面 noVNC + websockify (${bind_addr}:${web_port})"

    # Stop xRDP if switching modes
    local old_unit
    for old_unit in xrdp.service xrdp-sesman.service; do
        if unit_exists "${old_unit}"; then
            systemctl disable --now "${old_unit}" >/dev/null 2>&1 || true
        fi
    done

    apt_update_once
    apt-get install "${APT_OPTS[@]}" novnc websockify openssl

    # Lock internal TigerVNC strictly to 127.0.0.1
    setup_vnc_backend "127.0.0.1" "${vnc_internal_port}" "${resolution}" "${ui}" "${username}" "${password}"

    prepare_novnc_webroot

    local websockify_bin
    websockify_bin="$(command -v websockify || echo /usr/bin/websockify)"

    local tls_args=""
    if [[ "${web_tls}" == "true" ]]; then
        generate_web_tls_cert "${DVC_CERT_DIR}"
        tls_args="--cert=${DVC_CERT_DIR}/server.crt --key=${DVC_CERT_DIR}/server.key --ssl-only"
    fi

    cat > /etc/systemd/system/dvc-novnc.service <<EOF
[Unit]
Description=DVC-Fast Web Remote Desktop (noVNC + websockify)
After=network-online.target dvc-vnc.service
Requires=dvc-vnc.service

[Service]
Type=simple
ExecStart=${websockify_bin} --web=${DVC_INSTALL_DIR}/novnc-web ${tls_args} ${bind_addr}:${web_port} 127.0.0.1:${vnc_internal_port}
Restart=on-failure
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable dvc-novnc.service >/dev/null 2>&1
    systemctl restart dvc-novnc.service

    log_ok "瀏覽器遠端桌面 (dvc-novnc.service) 已啟動完成（TLS: ${web_tls}）。"
}
