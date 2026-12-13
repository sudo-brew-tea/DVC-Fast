#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast: Lightweight Linux GUI Remote Desktop Installer (v1.1.0)
# Supports Standard (Native) & Docker (Multi-Instance) modes,
# Openbox / LXDE / XFCE4, xRDP / VNC / Web (Self-Signed / Domain / IP Cert),
# and Trilingual Terminal UI (en / zh-TW / zh-CN).
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Load core and feature libraries
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"
# shellcheck source=lib/i18n.sh
source "${SCRIPT_DIR}/lib/i18n.sh"
# shellcheck source=lib/caddy.sh
source "${SCRIPT_DIR}/lib/caddy.sh"
# shellcheck source=lib/instances.sh
source "${SCRIPT_DIR}/lib/instances.sh"
# shellcheck source=lib/tui.sh
source "${SCRIPT_DIR}/lib/tui.sh"
# shellcheck source=lib/swap.sh
source "${SCRIPT_DIR}/lib/swap.sh"
# shellcheck source=lib/user.sh
source "${SCRIPT_DIR}/lib/user.sh"
# shellcheck source=lib/browser.sh
source "${SCRIPT_DIR}/lib/browser.sh"
# shellcheck source=lib/desktop.sh
source "${SCRIPT_DIR}/lib/desktop.sh"
# shellcheck source=lib/audio.sh
source "${SCRIPT_DIR}/lib/audio.sh"
# shellcheck source=lib/conn_xrdp.sh
source "${SCRIPT_DIR}/lib/conn_xrdp.sh"
# shellcheck source=lib/conn_vnc.sh
source "${SCRIPT_DIR}/lib/conn_vnc.sh"
# shellcheck source=lib/conn_web.sh
source "${SCRIPT_DIR}/lib/conn_web.sh"
# shellcheck source=lib/docker_mode.sh
source "${SCRIPT_DIR}/lib/docker_mode.sh"
# shellcheck source=lib/firewall.sh
source "${SCRIPT_DIR}/lib/firewall.sh"
# shellcheck source=lib/verify.sh
source "${SCRIPT_DIR}/lib/verify.sh"
# shellcheck source=lib/uninstall.sh
source "${SCRIPT_DIR}/lib/uninstall.sh"
# shellcheck source=lib/updater.sh
source "${SCRIPT_DIR}/lib/updater.sh"

# Default deployment parameters
DEPLOY_MODE="native"
INSTANCE_NAME=""
CONTAINER_NAME=""
COMPOSE_FILE=""
DATA_DIR=""
DESKTOP_UI="lxde"
CONN_MODE="xrdp"
BIND_ADDR="0.0.0.0"
PORT=""
VNC_INTERNAL_PORT="5901"
WEB_BACKEND_PORT="16080"
WEB_TLS=""
WEB_TLS_MODE=""
WEB_DOMAIN=""
VNC_RESOLUTION="1280x720"
RDP_USER="dvcuser"
RDP_PASS=""
GRANT_SUDO="false"
SWAP_SIZE_GB=""
INSTALL_FIREFOX="true"
ENABLE_DUMMY_AUDIO="true"
DOCKER_BASE_IMAGE=""

# Control flags
LOCK_DEPLOY_MODE="false"
NON_INTERACTIVE="false"
AUTO_PASS="false"
PASS_FROM_STDIN="false"
PASS_FILE=""
DRY_RUN="false"
FORCE_OS="false"
DO_UNINSTALL="false"
PURGE_UNINSTALL="false"
CLI_LANG=""

usage() {
    cat <<EOF
DVC-Fast v${DVC_VERSION} — Lightweight Linux GUI Remote Desktop Installer

Usage:
  sudo bash install.sh                     Launch trilingual interactive setup wizard
  sudo bash install.sh [OPTIONS...]        Deploy non-interactively or with preset flags

Deployment Options:
  --lang <en|zh-TW|zh-CN>                  Interface language (1=en, 2=zh-TW, 3=zh-CN)
  --mode <native|docker>                   Deployment mode: native (Standard) or docker (Multi-Instance)
  --instance <name>                        Docker instance name (e.g. dvc-1; auto-assigned if omitted)
  --ui <openbox|lxde|xfce4>                Desktop UI [default: lxde]
  --conn <xrdp|vnc|web>                    Connection protocol [default: xrdp]
  --bind <0.0.0.0|127.0.0.1>               Listen address [default: 0.0.0.0]
  --port <1024-65535|443>                  Custom port (443 allowed for Caddy HTTPS web mode)
  --user <username>                        Desktop username (non-root) [default: dvcuser]
  --auto-pass                              Auto-generate strong random password
  --pass-stdin                             Read login password from stdin
  --pass-file <path>                       Read login password from first line of file
  --grant-sudo <true|false>                Grant sudo to desktop user [default: false]
  --swap <GB>                              Host Swap size in GB (0 to skip; auto-suggested if omitted)
  --firefox <true|false>                   Install Mozilla native .deb Firefox [default: true]
  --audio <true|false>                     Configure Dummy Audio sink [default: true]
  --web-tls <true|false>                   Legacy shorthand for selfsigned/none TLS in web mode
  --web-tls-mode <none|selfsigned|domain|ip-cert>
                                           Web HTTPS certificate mode
  --web-domain <domain-or-ipv4>            Domain name (for domain) or Public IPv4 (for ip-cert)
  --resolution <WxH>                       Initial VNC/Web resolution [default: 1280x720]
  --docker-base <image>                    Override Docker base image (e.g. ubuntu:24.04)

Control Flags:
  --lock-mode                              Skip mode selector in wizard (used by DVC-Fast panel)
  -y, --non-interactive                    Skip interactive wizard and apply CLI options directly
  --dry-run                                Validate OS and parameters without modifying the system
  --force-os                               Bypass APT/Debian-family OS check
  --uninstall                              Uninstall DVC-Fast
  --purge                                  With --uninstall, delete all persisted data in ${DVC_INSTALL_DIR}
  -v, --version                            Print version
  -h, --help                               Show this help
EOF
}

# Verify a flag that takes a value actually received one before shift 2
require_arg_value() {
    local flag="$1"
    local argc="$2"
    if (( argc < 2 )); then
        die "Option ${flag} requires a value (run --help for usage)."
    fi
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --lang)            require_arg_value "$1" "$#"; CLI_LANG="$2"; shift 2 ;;
            --mode)            require_arg_value "$1" "$#"; DEPLOY_MODE="$2"; shift 2 ;;
            --instance)        require_arg_value "$1" "$#"; INSTANCE_NAME="$2"; shift 2 ;;
            --ui)              require_arg_value "$1" "$#"; DESKTOP_UI="$2"; shift 2 ;;
            --conn)            require_arg_value "$1" "$#"; CONN_MODE="$2"; shift 2 ;;
            --bind)            require_arg_value "$1" "$#"; BIND_ADDR="$2"; shift 2 ;;
            --port)            require_arg_value "$1" "$#"; PORT="$2"; shift 2 ;;
            --user)            require_arg_value "$1" "$#"; RDP_USER="$2"; shift 2 ;;
            --auto-pass)       AUTO_PASS="true"; shift ;;
            --pass-stdin)      PASS_FROM_STDIN="true"; shift ;;
            --pass-file)       require_arg_value "$1" "$#"; PASS_FILE="$2"; shift 2 ;;
            --grant-sudo)      require_arg_value "$1" "$#"; GRANT_SUDO="$2"; shift 2 ;;
            --swap)            require_arg_value "$1" "$#"; SWAP_SIZE_GB="$2"; shift 2 ;;
            --firefox)         require_arg_value "$1" "$#"; INSTALL_FIREFOX="$2"; shift 2 ;;
            --audio)           require_arg_value "$1" "$#"; ENABLE_DUMMY_AUDIO="$2"; shift 2 ;;
            --web-tls)         require_arg_value "$1" "$#"; WEB_TLS="$2"; shift 2 ;;
            --web-tls-mode)    require_arg_value "$1" "$#"; WEB_TLS_MODE="$2"; shift 2 ;;
            --web-domain)      require_arg_value "$1" "$#"; WEB_DOMAIN="$2"; shift 2 ;;
            --resolution)      require_arg_value "$1" "$#"; VNC_RESOLUTION="$2"; shift 2 ;;
            --docker-base)     require_arg_value "$1" "$#"; DOCKER_BASE_IMAGE="$2"; shift 2 ;;
            --lock-mode)       LOCK_DEPLOY_MODE="true"; shift ;;
            -y|--non-interactive) NON_INTERACTIVE="true"; shift ;;
            --dry-run)         DRY_RUN="true"; shift ;;
            --force-os)        FORCE_OS="true"; shift ;;
            --uninstall)       DO_UNINSTALL="true"; shift ;;
            --purge)           PURGE_UNINSTALL="true"; shift ;;
            -v|--version)      printf "DVC-Fast v%s\n" "${DVC_VERSION}"; exit 0 ;;
            -h|--help)         usage; exit 0 ;;
            *)                 die "Unknown option: $1 (run --help for usage)." ;;
        esac
    done
}

# Read previously deployed port for this target without mutating current variables
read_previous_port() {
    if [[ "${DEPLOY_MODE}" == "docker" ]]; then
        local inst_cfg
        inst_cfg="$(instance_config_path "${INSTANCE_NAME}")"
        if [[ -r "${inst_cfg}" ]]; then
            (
                # shellcheck source=/dev/null
                source "${inst_cfg}"
                printf "%s" "${PORT:-}"
            )
        fi
    elif [[ -r "${DVC_CONFIG_FILE}" ]]; then
        (
            # shellcheck source=/dev/null
            source "${DVC_CONFIG_FILE}"
            printf "%s" "${PORT:-}"
        )
    fi
}

install_self_files() {
    log_step "Installing DVC-Fast control panel and libraries to ${DVC_INSTALL_DIR}"

    local src_real dst_real
    src_real="$(readlink -f "${SCRIPT_DIR}")"
    install -d -m 0755 "${DVC_INSTALL_DIR}"
    dst_real="$(readlink -f "${DVC_INSTALL_DIR}")"

    if [[ "${src_real}" != "${dst_real}" ]]; then
        rm -rf "${DVC_INSTALL_DIR:?}/lib" \
               "${DVC_INSTALL_DIR:?}/bin" \
               "${DVC_INSTALL_DIR:?}/docker" \
               "${DVC_INSTALL_DIR:?}/scripts"
        cp -a "${SCRIPT_DIR}/install.sh" "${DVC_INSTALL_DIR}/install.sh"
        cp -a "${SCRIPT_DIR}/lib" "${DVC_INSTALL_DIR}/lib"
        cp -a "${SCRIPT_DIR}/bin" "${DVC_INSTALL_DIR}/bin"
        cp -a "${SCRIPT_DIR}/docker" "${DVC_INSTALL_DIR}/docker"
        if [[ -d "${SCRIPT_DIR}/scripts" ]]; then
            cp -a "${SCRIPT_DIR}/scripts" "${DVC_INSTALL_DIR}/scripts"
        fi
    fi

    chmod 755 "${DVC_INSTALL_DIR}/install.sh" \
              "${DVC_INSTALL_DIR}/bin/dvc-fast" \
              "${DVC_INSTALL_DIR}/docker/entrypoint.sh" \
              "${DVC_INSTALL_DIR}/docker/dvc-set-password.sh"

    install -d -m 0755 /usr/local/bin
    ln -sf "${DVC_INSTALL_DIR}/bin/dvc-fast" "${DVC_CLI_LINK}"
    ln -sf "${DVC_INSTALL_DIR}/bin/dvc-fast" "${DVC_CLI_LINK_UPPER}"
    log_ok "Global SSH panel commands registered: DVC-Fast / dvc-fast"
}

validate_all_parameters() {
    validate_deploy_mode "${DEPLOY_MODE}" || die "Invalid --mode: ${DEPLOY_MODE} (use native or docker)."
    validate_desktop_ui "${DESKTOP_UI}" || die "Invalid --ui: ${DESKTOP_UI} (use openbox, lxde, or xfce4)."
    validate_conn_mode "${CONN_MODE}" || die "Invalid --conn: ${CONN_MODE} (use xrdp, vnc, or web)."
    validate_bind_addr "${BIND_ADDR}" || die "Invalid --bind: ${BIND_ADDR}."

    # Resolve instance name
    if [[ "${DEPLOY_MODE}" == "docker" ]]; then
        if [[ -z "${INSTANCE_NAME}" ]]; then
            INSTANCE_NAME="$(suggest_next_instance_name)"
        fi
        validate_instance_name "${INSTANCE_NAME}" || die "Invalid --instance: ${INSTANCE_NAME}."
    else
        INSTANCE_NAME="native"
    fi

    # Resolve Web TLS mode (preserving legacy --web-tls true|false support)
    if [[ "${CONN_MODE}" == "web" ]]; then
        if [[ -z "${WEB_TLS_MODE}" ]]; then
            if [[ "${WEB_TLS}" == "true" ]]; then
                WEB_TLS_MODE="selfsigned"
            elif [[ "${WEB_TLS}" == "false" ]]; then
                WEB_TLS_MODE="none"
            elif [[ -n "${WEB_DOMAIN}" ]]; then
                if validate_ipv4 "${WEB_DOMAIN}"; then
                    WEB_TLS_MODE="ip-cert"
                else
                    WEB_TLS_MODE="domain"
                fi
            elif [[ "${BIND_ADDR}" != "127.0.0.1" ]]; then
                WEB_TLS_MODE="selfsigned"
            else
                WEB_TLS_MODE="none"
            fi
        fi
        validate_web_tls_mode "${WEB_TLS_MODE}" || die "Invalid --web-tls-mode: ${WEB_TLS_MODE}."

        if [[ "${WEB_TLS_MODE}" == "domain" ]]; then
            BIND_ADDR="0.0.0.0"
            validate_domain "${WEB_DOMAIN}" || die "A valid --web-domain is required when --web-tls-mode=domain."
        elif [[ "${WEB_TLS_MODE}" == "ip-cert" ]]; then
            BIND_ADDR="0.0.0.0"
            if [[ -z "${WEB_DOMAIN}" ]]; then
                WEB_DOMAIN="$(get_public_ip)"
            fi
            validate_ipv4 "${WEB_DOMAIN}" || die "A valid public IPv4 is required when --web-tls-mode=ip-cert."
        fi
    else
        WEB_TLS_MODE="none"
        WEB_DOMAIN=""
    fi
    sync_web_tls_vars

    local allow_443="false"
    if [[ "${CONN_MODE}" == "web" && ( "${WEB_TLS_MODE}" == "domain" || "${WEB_TLS_MODE}" == "ip-cert" ) ]]; then
        allow_443="true"
    fi

    if [[ -z "${PORT}" ]]; then
        PORT="$(suggest_free_port "${CONN_MODE}" "${WEB_TLS_MODE}" "${INSTANCE_NAME}")"
    fi
    validate_port "${PORT}" "${allow_443}" || die "Invalid --port: ${PORT}."

    # Avoid Native web mode collision between external port and internal VNC port
    if [[ "${DEPLOY_MODE}" == "native" && "${CONN_MODE}" == "web" ]]; then
        local resolved_vnc_port
        resolved_vnc_port="$(resolve_vnc_internal_port "${PORT}" "${VNC_INTERNAL_PORT}")"
        if [[ "${resolved_vnc_port}" != "${VNC_INTERNAL_PORT}" ]]; then
            log_info "Shifting internal VNC loopback port from ${VNC_INTERNAL_PORT} to ${resolved_vnc_port} to avoid port collision."
            VNC_INTERNAL_PORT="${resolved_vnc_port}"
        fi
        if [[ "${WEB_TLS_MODE}" == "domain" || "${WEB_TLS_MODE}" == "ip-cert" ]]; then
            WEB_BACKEND_PORT="$(allocate_unique_backend_port "${WEB_BACKEND_PORT}" "native")"
            if [[ "${WEB_BACKEND_PORT}" == "${VNC_INTERNAL_PORT}" ]]; then
                WEB_BACKEND_PORT="$(allocate_unique_backend_port "$((WEB_BACKEND_PORT + 1))" "native")"
            fi
        fi
    fi

    if [[ -z "${SWAP_SIZE_GB}" ]]; then
        SWAP_SIZE_GB="$(get_recommended_swap_gb)"
    fi
    validate_swap_gb "${SWAP_SIZE_GB}" || die "Invalid --swap: ${SWAP_SIZE_GB} (0-64)."

    validate_username "${RDP_USER}" || die "Invalid --user: ${RDP_USER}."
    validate_resolution "${VNC_RESOLUTION}" || die "Invalid --resolution: ${VNC_RESOLUTION}."

    case "${GRANT_SUDO}" in true|false) ;; *) die "Invalid --grant-sudo: ${GRANT_SUDO}." ;; esac
    case "${INSTALL_FIREFOX}" in true|false) ;; *) die "Invalid --firefox: ${INSTALL_FIREFOX}." ;; esac
    case "${ENABLE_DUMMY_AUDIO}" in true|false) ;; *) die "Invalid --audio: ${ENABLE_DUMMY_AUDIO}." ;; esac

    # Resolve password for non-interactive runs
    if [[ "${PASS_FROM_STDIN}" == "true" ]]; then
        IFS= read -r RDP_PASS || true
    elif [[ -n "${PASS_FILE}" ]]; then
        [[ -r "${PASS_FILE}" ]] || die "Cannot read password file: ${PASS_FILE}."
        IFS= read -r RDP_PASS < "${PASS_FILE}" || true
    elif [[ "${AUTO_PASS}" == "true" ]]; then
        if [[ "${CONN_MODE}" == "vnc" || "${CONN_MODE}" == "web" ]]; then
            RDP_PASS="$(generate_random_password 8)"
        else
            RDP_PASS="$(generate_random_password 14)"
        fi
    fi

    if [[ "${DRY_RUN}" != "true" ]]; then
        validate_password "${RDP_PASS}" || die "Password missing or invalid (min 6 chars, no colon :). Use --auto-pass, --pass-stdin, or --pass-file in non-interactive mode."
    fi
}

main() {
    parse_args "$@"

    if [[ -n "${CLI_LANG}" ]]; then
        DVC_LANG="$(normalize_lang "${CLI_LANG}")" || die "Invalid --lang: ${CLI_LANG} (use en, zh-TW, or zh-CN)."
    fi

    if [[ "${DO_UNINSTALL}" == "true" ]]; then
        require_root
        init_language "false"
        run_uninstall "${PURGE_UNINSTALL}"
        exit 0
    fi

    if [[ "${DRY_RUN}" != "true" ]]; then
        require_root
    fi

    detect_os "${FORCE_OS}"
    migrate_legacy_docker_if_needed

    if [[ "${NON_INTERACTIVE}" != "true" ]]; then
        if [[ ! -t 0 ]]; then
            die "Stdin is not an interactive TTY; pass --non-interactive with options."
        fi
        init_language "true"
        run_interactive_wizard
    else
        init_language "false"
    fi

    validate_all_parameters

    if [[ "${DRY_RUN}" == "true" ]]; then
        print_plan_summary
        log_ok "[DRY-RUN] System detection and parameter validation passed; no changes made."
        exit 0
    fi

    local prev_port=""
    prev_port="$(read_previous_port || true)"

    # 1. Install DVC-Fast program files and DVC-Fast / dvc-fast symlinks
    install_self_files

    # 2. Configure host-level Swap
    setup_swap "${SWAP_SIZE_GB}"

    # 3. Deploy selected mode (Native vs Docker Multi-Instance)
    if [[ "${DEPLOY_MODE}" == "docker" ]]; then
        deploy_docker_mode
        save_instance_config "${INSTANCE_NAME}"
        DVC_ACTIVE_MODE="docker"
        DVC_CURRENT_INSTANCE="${INSTANCE_NAME}"
        save_global_config
    else
        # Stop any leftover DVC-Fast Docker containers when switching to Standard (Native) mode
        stop_dvc_docker_container "false"

        setup_desktop_user "${RDP_USER}" "${RDP_PASS}" "${GRANT_SUDO}"
        setup_browser "${INSTALL_FIREFOX}"
        setup_desktop_ui "${DESKTOP_UI}" "${RDP_USER}" "${INSTALL_FIREFOX}"
        setup_dummy_audio "${ENABLE_DUMMY_AUDIO}" "${RDP_USER}"

        case "${CONN_MODE}" in
            xrdp)
                remove_caddy_site "native"
                setup_conn_xrdp "${BIND_ADDR}" "${PORT}"
                ;;
            vnc)
                remove_caddy_site "native"
                setup_conn_vnc "${BIND_ADDR}" "${PORT}" "${VNC_RESOLUTION}" "${DESKTOP_UI}" "${RDP_USER}" "${RDP_PASS}"
                ;;
            web)
                setup_conn_web "${BIND_ADDR}" "${PORT}" "${VNC_INTERNAL_PORT}" "${WEB_TLS_MODE}" "${WEB_DOMAIN}" "${WEB_BACKEND_PORT}" "${VNC_RESOLUTION}" "${DESKTOP_UI}" "${RDP_USER}" "${RDP_PASS}"
                ;;
        esac

        save_config
        DVC_ACTIVE_MODE="native"
        DVC_CURRENT_INSTANCE="native"
        save_global_config
    fi

    # 4. Clean stale firewall port (on reconfigure/reinstall) and apply new rules
    if [[ -n "${prev_port}" ]] && [[ "${prev_port}" != "${PORT}" || "${BIND_ADDR}" == "127.0.0.1" ]]; then
        cleanup_firewall_port_if_unused "${prev_port}" "${INSTANCE_NAME}"
    fi
    setup_firewall "${BIND_ADDR}" "${PORT}" "${DEPLOY_MODE}" "${WEB_TLS_MODE}"

    # 5. Verify deployment and display connection instructions
    verify_deployment
    print_connection_info "${RDP_PASS}"
}

main "$@"
