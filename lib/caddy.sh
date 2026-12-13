#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: caddy.sh
# Installs Caddy from official APT repo and manages modular per-instance
# reverse-proxy snippets for real Domain HTTPS and Public IP ACME certificates.
# ==============================================================================

if [[ -n "${_DVC_CADDY_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_CADDY_LOADED=1

ensure_caddy_installed() {
    log_step "Checking / Installing Caddy for Automatic HTTPS"

    if command -v caddy >/dev/null 2>&1; then
        log_ok "Caddy is already installed ($(caddy version 2>/dev/null | awk '{print $1}'))."
    else
        apt_update_once
        apt-get install "${APT_OPTS[@]}" debian-keyring debian-archive-keyring apt-transport-https curl gnupg

        install -d -m 0755 /usr/share/keyrings
        curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' \
            | gpg --dearmor --yes -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
        chmod 644 /usr/share/keyrings/caddy-stable-archive-keyring.gpg

        curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' \
            -o /etc/apt/sources.list.d/caddy-stable.list
        chmod 644 /etc/apt/sources.list.d/caddy-stable.list

        apt_update_once true
        apt-get install "${APT_OPTS[@]}" caddy
        log_ok "Caddy installed successfully."
    fi

    install -d -m 0755 "${DVC_CADDY_SNIPPETS_DIR}"

    # Ensure /etc/caddy/Caddyfile imports DVC-Fast modular snippets without wiping user sites
    local main_cf="/etc/caddy/Caddyfile"
    local import_line="import ${DVC_CADDY_SNIPPETS_DIR}/*.caddy"

    if [[ ! -f "${main_cf}" ]]; then
        printf "%s\n" "${import_line}" > "${main_cf}"
    else
        # Replace Caddy's stock placeholder ":80 { root * /usr/share/caddy ... }" if untouched
        local cf_content
        cf_content="$(cat "${main_cf}" 2>/dev/null || true)"
        if [[ "${cf_content}" == *"/usr/share/caddy"* && "${cf_content}" != *"${import_line}"* ]]; then
            cp -a "${main_cf}" "${main_cf}.bak.$(date +%Y%m%d_%H%M%S)"
            printf "# Managed by DVC-Fast (original backed up alongside)\n%s\n" "${import_line}" > "${main_cf}"
        elif [[ "${cf_content}" != *"${import_line}"* ]]; then
            printf "\n%s\n" "${import_line}" >> "${main_cf}"
        fi
    fi

    systemctl enable caddy >/dev/null 2>&1 || true
}

# Create or update a Caddy reverse proxy snippet for a Native or Docker instance
setup_caddy_site() {
    local site_id="$1"
    local tls_mode="$2"       # domain | ip-cert
    local target_host="$3"    # domain name or public IPv4
    local public_port="$4"
    local backend_port="$5"

    ensure_caddy_installed

    local snippet="${DVC_CADDY_SNIPPETS_DIR}/${site_id}.caddy"
    local site_addr=""
    if [[ "${public_port}" -eq 443 ]]; then
        site_addr="https://${target_host}"
    else
        site_addr="https://${target_host}:${public_port}"
    fi

    if [[ "${tls_mode}" == "ip-cert" ]]; then
        # Let's Encrypt IP address certificates require the 6-day shortlived ACME profile
        cat > "${snippet}" <<EOF
# DVC-Fast managed Caddy site (${site_id}) - Public IP Certificate
${site_addr} {
    tls {
        issuer acme {
            profile shortlived
        }
    }
    reverse_proxy 127.0.0.1:${backend_port}
}
EOF
    else
        # Standard Let's Encrypt domain certificate (auto-renewed by Caddy)
        cat > "${snippet}" <<EOF
# DVC-Fast managed Caddy site (${site_id}) - Domain Auto HTTPS
${site_addr} {
    reverse_proxy 127.0.0.1:${backend_port}
}
EOF
    fi

    chmod 644 "${snippet}"

    if ! caddy validate --config /etc/caddy/Caddyfile >/dev/null 2>&1; then
        log_err "Caddy configuration validation failed for ${snippet}; rolling back snippet."
        caddy validate --config /etc/caddy/Caddyfile || true
        rm -f "${snippet}"
        return 1
    fi

    if systemctl is-active --quiet caddy; then
        if ! systemctl reload caddy; then
            systemctl restart caddy || {
                log_err "Caddy failed to reload/restart. Check if port 80 or ${public_port} is occupied (journalctl -u caddy -n 30)."
                return 1
            }
        fi
    else
        if ! systemctl restart caddy; then
            log_err "Caddy failed to start. Check if port 80 or ${public_port} is occupied by another service (journalctl -u caddy -n 30)."
            return 1
        fi
    fi

    log_ok "Caddy HTTPS reverse proxy configured: ${site_addr} -> 127.0.0.1:${backend_port}"
    log_info "Note: Ensure TCP port 80 and TCP port ${public_port} are open in your cloud firewall for ACME issuance & renewal."
}

remove_caddy_site() {
    local site_id="$1"
    local snippet="${DVC_CADDY_SNIPPETS_DIR}/${site_id}.caddy"

    if [[ -f "${snippet}" ]]; then
        rm -f "${snippet}"
        if command -v caddy >/dev/null 2>&1 && systemctl is-active --quiet caddy 2>/dev/null; then
            if caddy validate --config /etc/caddy/Caddyfile >/dev/null 2>&1; then
                systemctl reload caddy >/dev/null 2>&1 || true
            fi
        fi
    fi
}
