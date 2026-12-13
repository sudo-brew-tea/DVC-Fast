#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: firewall.sh
# Configures UFW / iptables cleanly (pipe-free under pipefail), supports
# localhost-only zero-exposure mode and Caddy ACME port 80 rules.
# ==============================================================================

if [[ -n "${_DVC_FIREWALL_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_FIREWALL_LOADED=1

open_single_tcp_port() {
    local port="$1"
    local deploy_mode="${2:-native}"

    local ufw_handled=false
    if command -v ufw >/dev/null 2>&1; then
        local ufw_status
        ufw_status="$(ufw status 2>/dev/null || true)"
        if [[ "${ufw_status}" == *"Status: active"* ]]; then
            ufw allow "${port}/tcp" comment "DVC-Fast" >/dev/null
            log_ok "Allowed TCP ${port} via UFW."
            ufw_handled=true
        fi
    fi

    if [[ "${deploy_mode}" == "docker" && "${port}" != "80" ]]; then
        return 0
    fi

    if [[ "${ufw_handled}" != "true" ]]; then
        if command -v iptables >/dev/null 2>&1; then
            if ! iptables -C INPUT -p tcp --dport "${port}" -j ACCEPT 2>/dev/null; then
                iptables -I INPUT -p tcp --dport "${port}" -j ACCEPT
            fi
            if command -v netfilter-persistent >/dev/null 2>&1; then
                netfilter-persistent save >/dev/null 2>&1 || true
                log_ok "Allowed TCP ${port} via iptables (persisted)."
            else
                log_ok "Allowed TCP ${port} via iptables (please ensure cloud security group also allows TCP ${port})."
            fi
        fi
    fi
}

setup_firewall() {
    local bind_addr="$1"
    local port="$2"
    local deploy_mode="${3:-native}"
    local web_tls_mode="${4:-none}"

    log_step "Configuring Host Firewall (${bind_addr}:${port})"

    if [[ "${bind_addr}" == "127.0.0.1" && "${web_tls_mode}" != "domain" && "${web_tls_mode}" != "ip-cert" ]]; then
        log_ok "Bound strictly to 127.0.0.1:${port}; no external firewall ports opened."
        return 0
    fi

    open_single_tcp_port "${port}" "${deploy_mode}"

    # Caddy ACME HTTP-01 challenge requires TCP 80 for domain and public IP certificates
    if [[ "${web_tls_mode}" == "domain" || "${web_tls_mode}" == "ip-cert" ]]; then
        open_single_tcp_port "80" "native"
        log_info "TCP 80 opened for Caddy ACME certificate issuance & renewal."
    fi

    if [[ "${deploy_mode}" == "docker" ]]; then
        log_info "Ensure your cloud provider firewall / security group allows TCP ${port}."
    fi
}

cleanup_firewall_port() {
    local port="$1"
    if [[ -z "${port}" || "${port}" == "80" ]]; then
        return 0
    fi

    if command -v ufw >/dev/null 2>&1; then
        local ufw_status
        ufw_status="$(ufw status 2>/dev/null || true)"
        if [[ "${ufw_status}" == *"Status: active"* ]]; then
            ufw delete allow "${port}/tcp" >/dev/null 2>&1 || true
        fi
    fi

    if command -v iptables >/dev/null 2>&1; then
        while iptables -C INPUT -p tcp --dport "${port}" -j ACCEPT 2>/dev/null; do
            iptables -D INPUT -p tcp --dport "${port}" -j ACCEPT 2>/dev/null || break
        done
        if command -v netfilter-persistent >/dev/null 2>&1; then
            netfilter-persistent save >/dev/null 2>&1 || true
        fi
    fi
}

# Remove firewall rule for a port only if no other remaining DVC-Fast instance uses it
cleanup_firewall_port_if_unused() {
    local port="$1"
    local exclude_instance="${2:-}"
    if [[ -z "${port}" || "${port}" == "80" ]]; then
        return 0
    fi

    local name used_p
    while IFS= read -r name; do
        [[ -z "${name}" || "${name}" == "${exclude_instance}" ]] && continue
        used_p="$(
            load_instance_config "${name}" >/dev/null 2>&1 || exit 0
            printf "%s" "${PORT:-}"
        )"
        if [[ "${used_p}" == "${port}" ]]; then
            log_info "Keeping firewall rule for TCP ${port} (still used by instance [${name}])."
            return 0
        fi
    done < <(list_docker_instances)

    cleanup_firewall_port "${port}"
}
