#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: conn_web.sh
# Configures browser-based remote desktop via TigerVNC (localhost-only) +
# noVNC + websockify, supporting:
#   - none       : plain HTTP
#   - selfsigned : OpenSSL SAN self-signed HTTPS directly on websockify
#   - domain     : Caddy Let's Encrypt auto HTTPS reverse proxy
#   - ip-cert    : Caddy Let's Encrypt shortlived IP certificate reverse proxy
# ==============================================================================

if [[ -n "${_DVC_CONN_WEB_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_CONN_WEB_LOADED=1

generate_web_tls_cert() {
    local cert_dir="$1"
    if ! command -v openssl >/dev/null 2>&1; then
        apt_update_once
        apt-get install "${APT_OPTS[@]}" openssl
    fi
    install -d -m 0700 "${cert_dir}"

    local cert_file="${cert_dir}/server.crt"
    local key_file="${cert_dir}/server.key"

    if [[ -s "${cert_file}" && -s "${key_file}" ]]; then
        log_info "Reusing existing TLS certificate: ${cert_file}"
        return 0
    fi

    local pub_ip san_list
    pub_ip="$(get_public_ip)"
    san_list="DNS:localhost,IP:127.0.0.1"
    if [[ "${pub_ip}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
        san_list="${san_list},IP:${pub_ip}"
    fi

    log_info "Generating self-signed HTTPS/TLS certificate (${san_list})..."
    openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
        -subj "/CN=dvc-fast" \
        -addext "subjectAltName=${san_list}" \
        -keyout "${key_file}" \
        -out "${cert_file}" >/dev/null 2>&1

    chmod 600 "${key_file}"
    chmod 644 "${cert_file}"
    log_ok "Self-signed TLS certificate created in ${cert_dir}."
}

prepare_novnc_webroot() {
    local webroot="${DVC_INSTALL_DIR}/novnc-web"
    rm -rf "${webroot}"
    install -d -m 0755 "${webroot}"

    # Symlink all static noVNC assets cleanly from package directory
    local item
    for item in /usr/share/novnc/*; do
        [[ -e "${item}" ]] || continue
        ln -s "${item}" "${webroot}/$(basename "${item}")"
    done

    # Add friendly landing page that auto-connects with dynamic remote resizing
    rm -f "${webroot}/index.html"
    cat > "${webroot}/index.html" <<'EOF'
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta http-equiv="refresh" content="0; url=vnc.html?autoconnect=true&amp;resize=remote&amp;reconnect=true&amp;reconnect_delay=2000" />
  <title>DVC-Fast Web Desktop</title>
</head>
<body style="background:#14171d;color:#eceff4;font-family:sans-serif;padding:2rem;">
  <p>Connecting to DVC-Fast Web Desktop... <a style="color:#60a5fa;" href="vnc.html?autoconnect=true&amp;resize=remote&amp;reconnect=true&amp;reconnect_delay=2000">Launch Desktop</a></p>
</body>
</html>
EOF
}

setup_conn_web() {
    local bind_addr="$1"
    local web_port="$2"
    local vnc_internal_port="$3"
    local tls_mode="$4"
    local web_domain="$5"
    local backend_port="$6"
    local resolution="$7"
    local ui="$8"
    local username="$9"
    local password="${10}"

    log_step "Configuring Web Remote Desktop noVNC + websockify (TLS: ${tls_mode})"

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

    local ws_listen=""
    local tls_args=""
    case "${tls_mode}" in
        domain|ip-cert)
            # Caddy terminates TLS publicly and proxies to loopback websockify
            ws_listen="127.0.0.1:${backend_port}"
            tls_args=""
            ;;
        selfsigned)
            remove_caddy_site "native"
            generate_web_tls_cert "${DVC_CERT_DIR}"
            ws_listen="${bind_addr}:${web_port}"
            tls_args="--cert=${DVC_CERT_DIR}/server.crt --key=${DVC_CERT_DIR}/server.key --ssl-only"
            ;;
        none|*)
            remove_caddy_site "native"
            ws_listen="${bind_addr}:${web_port}"
            tls_args=""
            ;;
    esac

    cat > /etc/systemd/system/dvc-novnc.service <<EOF
[Unit]
Description=DVC-Fast Web Remote Desktop (noVNC + websockify)
After=network-online.target dvc-vnc.service
Requires=dvc-vnc.service

[Service]
Type=simple
ExecStart=${websockify_bin} --web=${DVC_INSTALL_DIR}/novnc-web ${tls_args} ${ws_listen} 127.0.0.1:${vnc_internal_port}
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable dvc-novnc.service >/dev/null 2>&1
    systemctl restart dvc-novnc.service

    if [[ "${tls_mode}" == "domain" || "${tls_mode}" == "ip-cert" ]]; then
        setup_caddy_site "native" "${tls_mode}" "${web_domain}" "${web_port}" "${backend_port}"
    fi

    log_ok "Web remote desktop (dvc-novnc.service) started (TLS mode: ${tls_mode})."
}
