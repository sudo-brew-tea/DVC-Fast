#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: verify.sh
# Post-deployment self-checks (socket binding, service/container/Caddy health,
# native Firefox check) and connection instructions summary.
# ==============================================================================

if [[ -n "${_DVC_VERIFY_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_VERIFY_LOADED=1

verify_listen_socket() {
    local expected_bind="$1"
    local expected_port="$2"

    local ss_out listen_addr=""
    local attempt
    for attempt in 1 2 3 4 5; do
        ss_out="$(ss -H -ltn 2>/dev/null || true)"
        listen_addr="$(awk -v p=":${expected_port}$" '$4 ~ p {print $4; exit}' <<< "${ss_out}")"
        if [[ -n "${listen_addr}" ]]; then
            break
        fi
        sleep 1
    done

    if [[ -z "${listen_addr}" ]]; then
        log_err "[Self-Check Failed] Port ${expected_port} is not listening!"
        return 1
    fi

    # Verify localhost binding did not accidentally expose publicly
    if [[ "${expected_bind}" == "127.0.0.1" ]] && [[ "${listen_addr}" != "127.0.0.1:${expected_port}" ]]; then
        log_err "[Security Check Failed] Expected 127.0.0.1:${expected_port}, but actually listening on ${listen_addr}!"
        return 1
    fi

    log_ok "[Check 1/3] Service is listening on ${listen_addr}"
    return 0
}

verify_deployment() {
    log_step "Running Post-Deployment Self-Check"
    sleep 2

    local check_bind="${BIND_ADDR}"
    if [[ "${CONN_MODE}" == "web" && ( "${WEB_TLS_MODE:-none}" == "domain" || "${WEB_TLS_MODE:-none}" == "ip-cert" ) ]]; then
        check_bind="0.0.0.0"
    fi

    # 1. Verify listening socket and bind address
    if ! verify_listen_socket "${check_bind}" "${PORT}"; then
        if [[ "${DEPLOY_MODE}" == "docker" ]]; then
            log_err "Inspect logs via: docker logs ${CONTAINER_NAME:-dvc-fast} --tail 40"
        else
            log_err "Inspect logs via: sudo DVC-Fast logs"
        fi
        return 1
    fi

    # 2. Verify backend service / container / Caddy health
    if [[ "${DEPLOY_MODE}" == "docker" ]]; then
        local cname="${CONTAINER_NAME:-dvc-fast}"
        local running_state
        running_state="$(docker inspect -f '{{.State.Running}}' "${cname}" 2>/dev/null || echo false)"
        if [[ "${running_state}" != "true" ]]; then
            log_err "[Check 2/3] Docker container ${cname} is not running!"
            return 1
        fi
        if [[ "${CONN_MODE}" == "web" && ( "${WEB_TLS_MODE:-none}" == "domain" || "${WEB_TLS_MODE:-none}" == "ip-cert" ) ]]; then
            if ! systemctl is-active --quiet caddy; then
                log_err "[Check 2/3] Caddy HTTPS service is not running!"
                return 1
            fi
            log_ok "[Check 2/3] Container ${cname} and Caddy HTTPS proxy are running"
        else
            log_ok "[Check 2/3] Docker container ${cname} is running"
        fi
    else
        case "${CONN_MODE}" in
            xrdp)
                if systemctl is-active --quiet xrdp && systemctl is-active --quiet xrdp-sesman; then
                    log_ok "[Check 2/3] xrdp and xrdp-sesman are active"
                else
                    log_err "[Check 2/3] xrdp or xrdp-sesman is not active!"
                    return 1
                fi
                ;;
            vnc)
                if systemctl is-active --quiet dvc-vnc.service; then
                    log_ok "[Check 2/3] dvc-vnc.service (TigerVNC) is active"
                else
                    log_err "[Check 2/3] dvc-vnc.service is not active!"
                    return 1
                fi
                ;;
            web)
                if systemctl is-active --quiet dvc-vnc.service && systemctl is-active --quiet dvc-novnc.service; then
                    if [[ "${WEB_TLS_MODE:-none}" == "domain" || "${WEB_TLS_MODE:-none}" == "ip-cert" ]]; then
                        if ! systemctl is-active --quiet caddy; then
                            log_err "[Check 2/3] Caddy HTTPS service is not active!"
                            return 1
                        fi
                        log_ok "[Check 2/3] dvc-vnc, dvc-novnc, and Caddy HTTPS are all active"
                    else
                        log_ok "[Check 2/3] dvc-vnc and dvc-novnc (noVNC) are active"
                    fi
                else
                    log_err "[Check 2/3] dvc-vnc or dvc-novnc is not active!"
                    return 1
                fi
                ;;
        esac
    fi

    # 3. Verify native .deb Firefox (not Snap)
    if [[ "${INSTALL_FIREFOX}" == "true" ]]; then
        if [[ "${DEPLOY_MODE}" == "docker" ]]; then
            local cname="${CONTAINER_NAME:-dvc-fast}"
            if docker exec "${cname}" bash -c 'command -v firefox >/dev/null 2>&1 || command -v firefox-esr >/dev/null 2>&1'; then
                log_ok "[Check 3/3] Native .deb Firefox is ready inside ${cname}"
            else
                log_warn "[Check 3/3] Firefox binary not detected inside ${cname}."
            fi
        else
            if (dpkg -s firefox >/dev/null 2>&1 || dpkg -s firefox-esr >/dev/null 2>&1) \
                && ! (command -v snap >/dev/null 2>&1 && snap list firefox >/dev/null 2>&1); then
                log_ok "[Check 3/3] Native .deb Firefox verified (non-Snap)"
            else
                log_warn "[Check 3/3] Firefox package state unexpected; check with dpkg -s firefox."
            fi
        fi
    else
        log_ok "[Check 3/3] Firefox installation skipped by user config"
    fi

    return 0
}

format_web_url() {
    local host="$1"
    local url_port="$2"
    local tls_mode="$3"
    local scheme="http"
    [[ "${tls_mode}" != "none" ]] && scheme="https"

    if [[ "${scheme}" == "https" && "${url_port}" -eq 443 ]]; then
        printf "https://%s/" "${host}"
    elif [[ "${scheme}" == "http" && "${url_port}" -eq 80 ]]; then
        printf "http://%s/" "${host}"
    else
        printf "%s://%s:%s/" "${scheme}" "${host}" "${url_port}"
    fi
}

print_connection_info() {
    local show_pass="${1:-}"
    local pub_ip
    pub_ip="$(get_public_ip)"

    sync_web_tls_vars

    printf "\n%b================================================================%b\n" "${C_GREEN}" "${C_NC}"
    printf "%b DVC-Fast Connection Details%b\n" "${C_BOLD}${C_GREEN}" "${C_NC}"
    printf "%b================================================================%b\n" "${C_GREEN}" "${C_NC}"
    printf "  Mode / Instance : %b%s / %s%b\n" "${C_YELLOW}" "${DEPLOY_MODE}" "${INSTANCE_NAME:-native}" "${C_NC}"
    printf "  Desktop UI      : %b%s%b\n" "${C_YELLOW}" "${DESKTOP_UI}" "${C_NC}"
    printf "  Protocol        : %b%s%b" "${C_YELLOW}" "${CONN_MODE}" "${C_NC}"
    if [[ "${CONN_MODE}" == "web" ]]; then
        printf " (TLS: %s)" "${WEB_TLS_MODE}"
    fi
    printf "\n"

    if [[ "${CONN_MODE}" == "web" && ( "${WEB_TLS_MODE}" == "domain" || "${WEB_TLS_MODE}" == "ip-cert" ) ]]; then
        local url
        url="$(format_web_url "${WEB_DOMAIN}" "${PORT}" "${WEB_TLS_MODE}")"
        printf "  Web Desktop URL : %b%s%b\n" "${C_YELLOW}" "${url}" "${C_NC}"
        printf "  Certificate     : %bCaddy Auto ACME (%s)%b\n" "${C_CYAN}" "${WEB_TLS_MODE}" "${C_NC}"
    elif [[ "${BIND_ADDR}" == "127.0.0.1" ]]; then
        local local_fwd_port="13389"
        [[ "${CONN_MODE}" == "vnc" ]] && local_fwd_port="15901"
        [[ "${CONN_MODE}" == "web" ]] && local_fwd_port="16080"

        printf "  Security Mode   : %bLocalhost Only (SSH Tunnel Required)%b\n" "${C_YELLOW}" "${C_NC}"
        printf "  SSH Tunnel Cmd  : %bssh -N -L %s:127.0.0.1:%s root@%s -p <SSH_PORT>%b\n" \
            "${C_CYAN}" "${local_fwd_port}" "${PORT}" "${pub_ip}" "${C_NC}"
        case "${CONN_MODE}" in
            xrdp) printf "  RDP Address     : %b127.0.0.1:%s%b (Session: Xorg)\n" "${C_YELLOW}" "${local_fwd_port}" "${C_NC}" ;;
            vnc)  printf "  VNC Address     : %b127.0.0.1:%s%b\n" "${C_YELLOW}" "${local_fwd_port}" "${C_NC}" ;;
            web)
                local url
                url="$(format_web_url "127.0.0.1" "${local_fwd_port}" "${WEB_TLS_MODE}")"
                printf "  Web Desktop URL : %b%s%b\n" "${C_YELLOW}" "${url}" "${C_NC}"
                ;;
        esac
    else
        case "${CONN_MODE}" in
            xrdp) printf "  RDP Address     : %b%s:%s%b (Session: Xorg)\n" "${C_YELLOW}" "${pub_ip}" "${PORT}" "${C_NC}" ;;
            vnc)  printf "  VNC Address     : %b%s:%s%b\n" "${C_YELLOW}" "${pub_ip}" "${PORT}" "${C_NC}" ;;
            web)
                local url
                url="$(format_web_url "${pub_ip}" "${PORT}" "${WEB_TLS_MODE}")"
                printf "  Web Desktop URL : %b%s%b\n" "${C_YELLOW}" "${url}" "${C_NC}"
                ;;
        esac
    fi

    printf "  Username        : %b%s%b\n" "${C_YELLOW}" "${RDP_USER}" "${C_NC}"
    if [[ -n "${show_pass}" ]]; then
        printf "  Password        : %b%s%b\n" "${C_YELLOW}" "${show_pass}" "${C_NC}"
        if [[ "${CONN_MODE}" == "vnc" || "${CONN_MODE}" == "web" ]] && (( ${#show_pass} > 8 )); then
            printf "  %b[Note] Standard VNC authenticates using the first 8 chars: %s%b\n" "${C_YELLOW}" "${show_pass:0:8}" "${C_NC}"
        fi
    else
        printf "  Password        : %b(hidden; reset via sudo DVC-Fast passwd)%b\n" "${C_DIM}" "${C_NC}"
    fi

    if [[ "${CONN_MODE}" == "web" && "${WEB_TLS_MODE}" == "selfsigned" ]]; then
        printf "  %b[Note] Self-signed HTTPS: accept the browser warning on first visit.%b\n" "${C_DIM}" "${C_NC}"
    fi
    printf "  Control Panel   : %bsudo DVC-Fast%b (or sudo dvc-fast)\n" "${C_CYAN}" "${C_NC}"
    printf "  Host Memory     :\n"
    free -h | sed 's/^/    /'
    printf "%b================================================================%b\n" "${C_GREEN}" "${C_NC}"
}
