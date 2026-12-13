#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Core Library: tui.sh
# Trilingual zero-dependency terminal interactive wizard supporting
# Standard (Native) mode, Docker Multi-Instance mode, and 4 Web HTTPS options.
# ==============================================================================

if [[ -n "${_DVC_TUI_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_TUI_LOADED=1

print_banner() {
    printf "%b" "${C_CYAN}${C_BOLD}"
    cat <<'EOF'
================================================================
  ____  __     __ ____      _____         _
 |  _ \ \ \   / // ___|    |  ___|_ _ ___| |_
 | | | | \ \ / /| |   _____| |_ / _` / __| __|
 | |_| |  \ V / | |__|_____|  _| (_| \__ \ |_
 |____/    \_/   \____|    |_|  \__,_|___/\__|
EOF
    printf "  %s (v%s)\n" "$(tr_msg banner_sub)" "${DVC_VERSION}"
    printf "================================================================%b\n\n" "${C_NC}"
}

print_system_summary() {
    local ram_mb swap_mb docker_state
    ram_mb="$(get_total_ram_mb)"
    swap_mb="$(get_total_swap_mb)"
    if command -v docker >/dev/null 2>&1; then
        docker_state="$(tr_msg docker_installed) ($(docker --version 2>/dev/null | awk '{print $3}' | tr -d ','))"
    else
        docker_state="$(tr_msg docker_not_installed)"
    fi

    printf "%b%s%b\n" "${C_BOLD}" "$(tr_msg sys_detect)" "${C_NC}"
    printf "  %s : %s (%s)\n" "$(tr_msg lbl_os)" "${HOST_OS_PRETTY}" "${HOST_ARCH}"
    printf "  %s : %s MB RAM / %s MB Swap\n" "$(tr_msg lbl_mem)" "${ram_mb}" "${swap_mb}"
    printf "  %s : %s\n\n" "$(tr_msg lbl_docker)" "${docker_state}"
}

# Prompt for text input with an optional default value
prompt_input() {
    local label="$1"
    local default_val="$2"
    local input=""
    if [[ -n "${default_val}" ]]; then
        read -r -p "${label} [$(tr_msg default_lbl): ${default_val}]: " input
        printf "%s" "${input:-${default_val}}"
    else
        read -r -p "${label}: " input
        printf "%s" "${input}"
    fi
}

# Prompt for yes/no confirmation
prompt_yes_no() {
    local question="$1"
    local default_ans="${2:-y}"
    local hint="[Y/n]"
    [[ "${default_ans}" == "n" ]] && hint="[y/N]"

    local ans=""
    while true; do
        read -r -p "${question} ${hint}: " ans
        ans="${ans:-${default_ans}}"
        case "${ans,,}" in
            y|yes) return 0 ;;
            n|no)  return 1 ;;
            *) printf "%b%s%b\n" "${C_YELLOW}" "$(tr_msg err_yn)" "${C_NC}" ;;
        esac
    done
}

# Step 1: Select deployment mode (Native vs Docker Multi-Instance)
tui_select_deploy_mode() {
    if [[ "${LOCK_DEPLOY_MODE:-false}" != "true" ]]; then
        printf "%b%s%b\n" "${C_BOLD}${C_CYAN}" "$(tr_msg step_mode)" "${C_NC}"
        printf "  1) %s\n" "$(tr_msg mode_native_opt)"
        printf "  2) %s\n" "$(tr_msg mode_docker_opt)"

        local default_choice="1"
        [[ "${DEPLOY_MODE:-native}" == "docker" ]] && default_choice="2"

        local choice
        while true; do
            read -r -p "$(tr_msg prompt_choice) [1-2] ($(tr_msg default_lbl) ${default_choice}): " choice
            choice="${choice:-${default_choice}}"
            case "${choice}" in
                1) DEPLOY_MODE="native"; break ;;
                2) DEPLOY_MODE="docker"; break ;;
                *) log_warn "$(tr_msg err_invalid_choice)" ;;
            esac
        done
    fi

    if [[ "${DEPLOY_MODE}" == "docker" ]]; then
        local suggested_name
        suggested_name="${INSTANCE_NAME:-$(suggest_next_instance_name)}"
        while true; do
            INSTANCE_NAME="$(prompt_input "$(tr_msg prompt_instance_name)" "${suggested_name}")"
            if ! validate_instance_name "${INSTANCE_NAME}"; then
                log_warn "$(tr_msg err_instance_name)"
                continue
            fi
            if instance_exists "${INSTANCE_NAME}"; then
                if prompt_yes_no "$(tr_msg warn_instance_exists) [${INSTANCE_NAME}]" "n"; then
                    break
                fi
                suggested_name="$(suggest_next_instance_name)"
                continue
            fi
            break
        done
    else
        INSTANCE_NAME="native"
    fi
}

# Step 2: Select desktop UI
tui_select_desktop_ui() {
    printf "\n%b%s%b\n" "${C_BOLD}${C_CYAN}" "$(tr_msg step_ui)" "${C_NC}"
    printf "  1) %s\n" "$(tr_msg ui_openbox)"
    printf "  2) %s\n" "$(tr_msg ui_lxde)"
    printf "  3) %s\n" "$(tr_msg ui_xfce4)"

    local choice
    while true; do
        read -r -p "$(tr_msg prompt_choice) [1-3] ($(tr_msg default_lbl) 2): " choice
        choice="${choice:-2}"
        case "${choice}" in
            1) DESKTOP_UI="openbox"; return 0 ;;
            2) DESKTOP_UI="lxde"; return 0 ;;
            3) DESKTOP_UI="xfce4"; return 0 ;;
            *) log_warn "$(tr_msg err_invalid_choice)" ;;
        esac
    done
}

# Step 3: Select connection protocol
tui_select_conn_mode() {
    printf "\n%b%s%b\n" "${C_BOLD}${C_CYAN}" "$(tr_msg step_conn)" "${C_NC}"
    printf "  1) %s\n" "$(tr_msg conn_xrdp)"
    printf "  2) %s\n" "$(tr_msg conn_vnc)"
    printf "  3) %s\n" "$(tr_msg conn_web)"

    local choice
    while true; do
        read -r -p "$(tr_msg prompt_choice) [1-3] ($(tr_msg default_lbl) 1): " choice
        choice="${choice:-1}"
        case "${choice}" in
            1) CONN_MODE="xrdp"; return 0 ;;
            2) CONN_MODE="vnc"; return 0 ;;
            3) CONN_MODE="web"; return 0 ;;
            *) log_warn "$(tr_msg err_invalid_choice)" ;;
        esac
    done
}

# Reusable interactive selector for Web HTTPS mode (selfsigned / domain / ip-cert / none)
tui_select_web_tls_mode() {
    printf "\n%b%s%b\n" "${C_BOLD}" "$(tr_msg tls_title)" "${C_NC}"
    printf "  1) %s\n" "$(tr_msg tls_selfsigned)"
    printf "  2) %s\n" "$(tr_msg tls_domain)"
    printf "  3) %s\n" "$(tr_msg tls_ipcert)"
    printf "  4) %s\n" "$(tr_msg tls_none)"

    local default_tls_opt="1"
    [[ "${BIND_ADDR}" == "127.0.0.1" ]] && default_tls_opt="4"

    local choice
    while true; do
        read -r -p "$(tr_msg prompt_choice) [1-4] ($(tr_msg default_lbl) ${default_tls_opt}): " choice
        choice="${choice:-${default_tls_opt}}"
        case "${choice}" in
            1)
                WEB_TLS_MODE="selfsigned"
                WEB_DOMAIN=""
                break
                ;;
            2)
                WEB_TLS_MODE="domain"
                BIND_ADDR="0.0.0.0"
                while true; do
                    WEB_DOMAIN="$(prompt_input "$(tr_msg prompt_domain)" "${WEB_DOMAIN:-}")"
                    if validate_domain "${WEB_DOMAIN}"; then
                        break
                    fi
                    log_warn "$(tr_msg err_domain)"
                done
                break
                ;;
            3)
                WEB_TLS_MODE="ip-cert"
                BIND_ADDR="0.0.0.0"
                local detected_ip
                detected_ip="$(get_public_ip)"
                [[ "${detected_ip}" == "<YOUR_VPS_IP>" ]] && detected_ip=""
                while true; do
                    WEB_DOMAIN="$(prompt_input "$(tr_msg prompt_ip_cert)" "${detected_ip}")"
                    if validate_ipv4 "${WEB_DOMAIN}"; then
                        break
                    fi
                    log_warn "$(tr_msg err_ipv4)"
                done
                break
                ;;
            4)
                WEB_TLS_MODE="none"
                WEB_DOMAIN=""
                break
                ;;
            *)
                log_warn "$(tr_msg err_invalid_choice)"
                ;;
        esac
    done
    sync_web_tls_vars
}

# Step 4: Configure network binding, Web HTTPS mode, port, and resolution
tui_select_network() {
    printf "\n%b%s%b\n" "${C_BOLD}${C_CYAN}" "$(tr_msg step_net)" "${C_NC}"
    printf "  1) %s\n" "$(tr_msg bind_public)"
    printf "  2) %s\n" "$(tr_msg bind_local)"

    local choice
    while true; do
        read -r -p "$(tr_msg prompt_choice) [1-2] ($(tr_msg default_lbl) 1): " choice
        choice="${choice:-1}"
        case "${choice}" in
            1) BIND_ADDR="0.0.0.0"; break ;;
            2) BIND_ADDR="127.0.0.1"; break ;;
            *) log_warn "$(tr_msg err_invalid_choice)" ;;
        esac
    done

    if [[ "${CONN_MODE}" == "web" ]]; then
        tui_select_web_tls_mode
    else
        WEB_TLS_MODE="none"
        WEB_DOMAIN=""
        sync_web_tls_vars
    fi

    local allow_443="false"
    if [[ "${CONN_MODE}" == "web" && ( "${WEB_TLS_MODE}" == "domain" || "${WEB_TLS_MODE}" == "ip-cert" ) ]]; then
        allow_443="true"
    fi

    local default_port
    default_port="$(suggest_free_port "${CONN_MODE}" "${WEB_TLS_MODE}" "${INSTANCE_NAME:-}")"
    while true; do
        PORT="$(prompt_input "$(tr_msg prompt_port)" "${default_port}")"
        if ! validate_port "${PORT}" "${allow_443}"; then
            log_warn "$(tr_msg err_port)"
            continue
        fi
        if is_port_allocated_anywhere "${PORT}" "${INSTANCE_NAME:-}"; then
            if prompt_yes_no "$(tr_msg warn_port_used) (${PORT})" "n"; then
                break
            fi
            continue
        fi
        break
    done

    if [[ "${CONN_MODE}" == "vnc" || "${CONN_MODE}" == "web" ]]; then
        while true; do
            VNC_RESOLUTION="$(prompt_input "$(tr_msg prompt_res)" "1280x720")"
            if validate_resolution "${VNC_RESOLUTION}"; then
                break
            fi
            log_warn "$(tr_msg err_res)"
        done
    fi
}

# Step 5: Configure desktop user account and credentials
tui_select_credentials() {
    printf "\n%b%s%b\n" "${C_BOLD}${C_CYAN}" "$(tr_msg step_cred)" "${C_NC}"

    while true; do
        RDP_USER="$(prompt_input "$(tr_msg prompt_user)" "dvcuser")"
        if validate_username "${RDP_USER}"; then
            break
        fi
        log_warn "$(tr_msg err_user)"
    done

    if [[ "${CONN_MODE}" == "vnc" || "${CONN_MODE}" == "web" ]]; then
        log_warn "$(tr_msg warn_vnc_8char)"
    fi

    if prompt_yes_no "$(tr_msg prompt_auto_pass)" "y"; then
        if [[ "${CONN_MODE}" == "vnc" || "${CONN_MODE}" == "web" ]]; then
            RDP_PASS="$(generate_random_password 8)"
        else
            RDP_PASS="$(generate_random_password 14)"
        fi
        log_ok "$(tr_msg ok_auto_pass)"
    else
        local p1="" p2=""
        while true; do
            read -r -s -p "$(tr_msg prompt_pass1)" p1
            printf "\n"
            if ! validate_password "${p1}"; then
                log_warn "$(tr_msg err_pass_invalid)"
                continue
            fi
            read -r -s -p "$(tr_msg prompt_pass2)" p2
            printf "\n"
            if [[ "${p1}" != "${p2}" ]]; then
                log_warn "$(tr_msg err_pass_mismatch)"
                continue
            fi
            RDP_PASS="${p1}"
            break
        done
    fi

    if prompt_yes_no "$(tr_msg prompt_sudo)" "n"; then
        GRANT_SUDO="true"
    else
        GRANT_SUDO="false"
    fi
}

# Step 6: Configure Swap, Firefox, and Dummy Audio
tui_select_extras() {
    printf "\n%b%s%b\n" "${C_BOLD}${C_CYAN}" "$(tr_msg step_extras)" "${C_NC}"

    local rec_swap
    rec_swap="$(get_recommended_swap_gb)"
    while true; do
        SWAP_SIZE_GB="$(prompt_input "$(tr_msg prompt_swap)" "${rec_swap}")"
        if validate_swap_gb "${SWAP_SIZE_GB}"; then
            break
        fi
        log_warn "$(tr_msg err_swap)"
    done

    if prompt_yes_no "$(tr_msg prompt_firefox)" "y"; then
        INSTALL_FIREFOX="true"
    else
        INSTALL_FIREFOX="false"
    fi

    if prompt_yes_no "$(tr_msg prompt_audio)" "y"; then
        ENABLE_DUMMY_AUDIO="true"
    else
        ENABLE_DUMMY_AUDIO="false"
    fi
}

print_plan_summary() {
    printf "\n%b================================================================%b\n" "${C_GREEN}" "${C_NC}"
    printf "%b %s%b\n" "${C_BOLD}${C_GREEN}" "$(tr_msg plan_title)" "${C_NC}"
    printf "%b================================================================%b\n" "${C_GREEN}" "${C_NC}"
    printf "  Mode / Instance : %b%s / %s%b\n" "${C_YELLOW}" "${DEPLOY_MODE}" "${INSTANCE_NAME:-native}" "${C_NC}"
    printf "  Desktop UI      : %b%s%b\n" "${C_YELLOW}" "${DESKTOP_UI}" "${C_NC}"
    printf "  Protocol        : %b%s%b\n" "${C_YELLOW}" "${CONN_MODE}" "${C_NC}"
    printf "  Bind & Port     : %b%s:%s%b\n" "${C_YELLOW}" "${BIND_ADDR}" "${PORT}" "${C_NC}"
    if [[ "${CONN_MODE}" == "web" ]]; then
        printf "  Web HTTPS Mode  : %b%s%b" "${C_YELLOW}" "${WEB_TLS_MODE}" "${C_NC}"
        if [[ -n "${WEB_DOMAIN:-}" ]]; then
            printf " (%s)" "${WEB_DOMAIN}"
        fi
        printf "\n"
    fi
    if [[ "${CONN_MODE}" == "vnc" || "${CONN_MODE}" == "web" ]]; then
        printf "  Resolution      : %b%s%b\n" "${C_YELLOW}" "${VNC_RESOLUTION}" "${C_NC}"
    fi
    printf "  Desktop User    : %b%s%b (sudo: %s)\n" "${C_YELLOW}" "${RDP_USER}" "${C_NC}" "${GRANT_SUDO}"
    printf "  Host Swap       : %b%s GB%b\n" "${C_YELLOW}" "${SWAP_SIZE_GB}" "${C_NC}"
    printf "  Native Firefox  : %b%s%b\n" "${C_YELLOW}" "${INSTALL_FIREFOX}" "${C_NC}"
    printf "  Dummy Audio     : %b%s%b\n" "${C_YELLOW}" "${ENABLE_DUMMY_AUDIO}" "${C_NC}"
    printf "%b================================================================%b\n" "${C_GREEN}" "${C_NC}"
}

run_interactive_wizard() {
    print_banner
    print_system_summary

    while true; do
        tui_select_deploy_mode
        tui_select_desktop_ui
        tui_select_conn_mode
        tui_select_network
        tui_select_credentials
        tui_select_extras

        print_plan_summary

        # Inner confirmation loop prevents typos from restarting Step 1
        local confirm=""
        while true; do
            read -r -p "$(tr_msg prompt_confirm_deploy)" confirm
            confirm="${confirm:-y}"
            case "${confirm,,}" in
                y|yes) return 0 ;;
                r|retry) printf "\n"; break ;;
                n|no) log_info "$(tr_msg cancelled)"; exit 0 ;;
                *) log_warn "$(tr_msg err_invalid_choice)" ;;
            esac
        done
    done
}
