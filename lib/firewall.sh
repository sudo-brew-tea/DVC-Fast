#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: firewall.sh
# Configures UFW / iptables cleanly (pipe-free under pipefail) and handles
# localhost-only zero-exposure mode + optional iptables persistence.
# ==============================================================================

if [[ -n "${_DVC_FIREWALL_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_FIREWALL_LOADED=1

setup_firewall() {
    local bind_addr="$1"
    local port="$2"
    local deploy_mode="${3:-native}"

    log_step "設定主機防火牆規則 (${bind_addr}:${port})"

    if [[ "${bind_addr}" == "127.0.0.1" ]]; then
        log_ok "服務僅綁定本機 127.0.0.1:${port}，無需對外放行防火牆連接埠。"
        return 0
    fi

    local ufw_handled=false
    if command -v ufw >/dev/null 2>&1; then
        local ufw_status
        ufw_status="$(ufw status 2>/dev/null || true)"
        if [[ "${ufw_status}" == *"Status: active"* ]]; then
            ufw allow "${port}/tcp" comment "DVC-Fast" >/dev/null
            log_ok "已透過 UFW 放行 TCP ${port}。"
            ufw_handled=true
        fi
    fi

    if [[ "${deploy_mode}" == "docker" ]]; then
        log_info "Docker 模式會透過容器連接埠映射管理對外轉發；請同步確認雲端廠商後台安全組已放行 TCP ${port}。"
        return 0
    fi

    if [[ "${ufw_handled}" != "true" ]]; then
        if command -v iptables >/dev/null 2>&1; then
            if ! iptables -C INPUT -p tcp --dport "${port}" -j ACCEPT 2>/dev/null; then
                iptables -I INPUT -p tcp --dport "${port}" -j ACCEPT
            fi
            if command -v netfilter-persistent >/dev/null 2>&1; then
                netfilter-persistent save >/dev/null 2>&1 || true
                log_ok "已透過 iptables 放行 TCP ${port} 並透過 netfilter-persistent 持久化。"
            else
                log_ok "已透過 iptables 放行 TCP ${port}。"
                log_warn "注意：未偵測到 UFW 或 netfilter-persistent，iptables 規則重開機後不會保留；請確認雲端後台安全組亦已放行 TCP ${port}。"
            fi
        else
            log_warn "系統未安裝 UFW 與 iptables，請直接於雲端主機後台安全組放行 TCP ${port}。"
        fi
    fi
}

cleanup_firewall_port() {
    local port="$1"
    if [[ -z "${port}" ]]; then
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
