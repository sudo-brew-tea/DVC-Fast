#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast: Lightweight Linux GUI Remote Desktop Installer
# Supports Native & Docker modes, Openbox / LXDE / XFCE4, xRDP / VNC / Web.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Load core and feature libraries
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"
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

# Default deployment parameters
DEPLOY_MODE="native"
DESKTOP_UI="lxde"
CONN_MODE="xrdp"
BIND_ADDR="0.0.0.0"
PORT=""
VNC_INTERNAL_PORT="5901"
WEB_TLS=""
VNC_RESOLUTION="1280x720"
RDP_USER="dvcuser"
RDP_PASS=""
GRANT_SUDO="false"
SWAP_SIZE_GB=""
INSTALL_FIREFOX="true"
ENABLE_DUMMY_AUDIO="true"
DOCKER_BASE_IMAGE=""

# Control flags
NON_INTERACTIVE="false"
AUTO_PASS="false"
PASS_FROM_STDIN="false"
PASS_FILE=""
DRY_RUN="false"
FORCE_OS="false"
DO_UNINSTALL="false"
PURGE_UNINSTALL="false"

usage() {
    cat <<EOF
DVC-Fast v${DVC_VERSION} — Linux 輕量級遠端桌面一鍵部署工具

用法：
  sudo bash install.sh                     啟動純終端機互動設定選單（推薦）
  sudo bash install.sh [選項...]           使用指令列參數部署或自動化執行

常用選項：
  --mode <native|docker>       部署模式：native (本機原生) 或 docker (容器模式) [預設: native]
  --ui <openbox|lxde|xfce4>    桌面 UI：openbox (極簡) / lxde (輕量) / xfce4 (完整) [預設: lxde]
  --conn <xrdp|vnc|web>        連線模式：xrdp / vnc / web (noVNC 瀏覽器) [預設: xrdp]
  --bind <0.0.0.0|127.0.0.1>   監聽位址：0.0.0.0 (公網) 或 127.0.0.1 (SSH 通道) [預設: 0.0.0.0]
  --port <1024-65535>          自訂連接埠（預設依協定：xrdp=33899, vnc=59011, web=6080）
  --user <username>            桌面使用者名稱（不可為 root）[預設: dvcuser]
  --auto-pass                  自動產生隨機強密碼（搭配 --non-interactive）
  --pass-stdin                 從標準輸入讀取登入密碼（避免明文殘留於命令紀錄）
  --pass-file <path>           從檔案第一行讀取登入密碼
  --grant-sudo <true|false>    是否賦予桌面帳號 sudo 權限 [預設: false]
  --swap <GB>                  Swap 目標大小（0 代表略過；未指定則依 RAM 智慧建議）
  --firefox <true|false>       是否安裝 Mozilla 原生 .deb 繁中 Firefox [預設: true]
  --audio <true|false>         是否配置無音效卡虛擬音訊 (Dummy Audio) [預設: true]
  --web-tls <true|false>       web 模式是否啟用自動自簽 HTTPS（公網預設 true）
  --resolution <WxH>           vnc/web 初始解析度 [預設: 1280x720]
  --docker-base <image>        覆寫 Docker 基底映像（如 ubuntu:24.04）

控制參數：
  -y, --non-interactive        跳過互動選單，直接套用參數執行
  --dry-run                    僅驗證系統與參數並輸出計畫，不修改系統
  --force-os                   略過系統相容檢查強制執行
  --uninstall                  執行安全卸載
  --purge                      搭配 --uninstall 一併清除 ${DVC_INSTALL_DIR} 全部資料
  -v, --version                顯示版本號
  -h, --help                   顯示此說明
EOF
}

# Verify a flag that takes a value actually received one before shift 2
require_arg_value() {
    local flag="$1"
    local argc="$2"
    if (( argc < 2 )); then
        die "參數 ${flag} 缺少對應數值（請使用 --help 查看支援用法）"
    fi
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --mode)            require_arg_value "$1" "$#"; DEPLOY_MODE="$2"; shift 2 ;;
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
            --resolution)      require_arg_value "$1" "$#"; VNC_RESOLUTION="$2"; shift 2 ;;
            --docker-base)     require_arg_value "$1" "$#"; DOCKER_BASE_IMAGE="$2"; shift 2 ;;
            -y|--non-interactive) NON_INTERACTIVE="true"; shift ;;
            --dry-run)         DRY_RUN="true"; shift ;;
            --force-os)        FORCE_OS="true"; shift ;;
            --uninstall)       DO_UNINSTALL="true"; shift ;;
            --purge)           PURGE_UNINSTALL="true"; shift ;;
            -v|--version)      printf "DVC-Fast v%s\n" "${DVC_VERSION}"; exit 0 ;;
            -h|--help)         usage; exit 0 ;;
            *)                 die "未知參數：$1（請使用 --help 查看支援參數）" ;;
        esac
    done
}

# Read previous deployed port without mutating current shell variables
read_previous_port() {
    if [[ -r "${DVC_CONFIG_FILE}" ]]; then
        (
            # shellcheck source=/dev/null
            source "${DVC_CONFIG_FILE}"
            printf "%s" "${PORT:-}"
        )
    fi
}

install_self_files() {
    log_step "安裝 DVC-Fast 管理程式至 ${DVC_INSTALL_DIR}"

    local src_real dst_real
    src_real="$(readlink -f "${SCRIPT_DIR}")"
    install -d -m 0755 "${DVC_INSTALL_DIR}"
    dst_real="$(readlink -f "${DVC_INSTALL_DIR}")"

    if [[ "${src_real}" != "${dst_real}" ]]; then
        rm -rf "${DVC_INSTALL_DIR:?}/lib" "${DVC_INSTALL_DIR:?}/bin" "${DVC_INSTALL_DIR:?}/docker"
        cp -a "${SCRIPT_DIR}/install.sh" "${DVC_INSTALL_DIR}/install.sh"
        cp -a "${SCRIPT_DIR}/lib" "${DVC_INSTALL_DIR}/lib"
        cp -a "${SCRIPT_DIR}/bin" "${DVC_INSTALL_DIR}/bin"
        cp -a "${SCRIPT_DIR}/docker" "${DVC_INSTALL_DIR}/docker"
    fi

    chmod 755 "${DVC_INSTALL_DIR}/install.sh" \
              "${DVC_INSTALL_DIR}/bin/dvc-fast" \
              "${DVC_INSTALL_DIR}/docker/entrypoint.sh" \
              "${DVC_INSTALL_DIR}/docker/dvc-set-password.sh"

    install -d -m 0755 /usr/local/bin
    ln -sf "${DVC_INSTALL_DIR}/bin/dvc-fast" "${DVC_CLI_LINK}"
    log_ok "已建立全域維運指令：${DVC_CLI_LINK}"
}

validate_all_parameters() {
    validate_deploy_mode "${DEPLOY_MODE}" || die "無效的 --mode：${DEPLOY_MODE}（僅支援 native / docker）"
    validate_desktop_ui "${DESKTOP_UI}" || die "無效的 --ui：${DESKTOP_UI}（僅支援 openbox / lxde / xfce4）"
    validate_conn_mode "${CONN_MODE}" || die "無效的 --conn：${CONN_MODE}（僅支援 xrdp / vnc / web）"
    validate_bind_addr "${BIND_ADDR}" || die "無效的 --bind：${BIND_ADDR}"

    if [[ -z "${PORT}" ]]; then
        PORT="$(default_port_for_conn "${CONN_MODE}")"
    fi
    validate_port "${PORT}" || die "無效的 --port：${PORT}（必須為 1024～65535）"

    # Avoid Native web mode collision between external noVNC port and internal VNC port
    if [[ "${DEPLOY_MODE}" == "native" && "${CONN_MODE}" == "web" ]]; then
        local resolved_vnc_port
        resolved_vnc_port="$(resolve_vnc_internal_port "${PORT}" "${VNC_INTERNAL_PORT}")"
        if [[ "${resolved_vnc_port}" != "${VNC_INTERNAL_PORT}" ]]; then
            log_info "對外 Web 埠與預設內部 VNC 埠 (${VNC_INTERNAL_PORT}) 相同，已自動將內部 VNC 埠調整為 ${resolved_vnc_port}。"
            VNC_INTERNAL_PORT="${resolved_vnc_port}"
        fi
    fi

    if [[ -z "${WEB_TLS}" ]]; then
        if [[ "${CONN_MODE}" == "web" && "${BIND_ADDR}" != "127.0.0.1" ]]; then
            WEB_TLS="true"
        else
            WEB_TLS="false"
        fi
    fi

    if [[ -z "${SWAP_SIZE_GB}" ]]; then
        SWAP_SIZE_GB="$(get_recommended_swap_gb)"
    fi
    validate_swap_gb "${SWAP_SIZE_GB}" || die "無效的 --swap：${SWAP_SIZE_GB}（必須為 0～64）"

    validate_username "${RDP_USER}" || die "無效的 --user：${RDP_USER}（不可為 root，且須符合 Linux 帳號規則）"
    validate_resolution "${VNC_RESOLUTION}" || die "無效的 --resolution：${VNC_RESOLUTION}（格式範例：1280x720）"

    case "${GRANT_SUDO}" in true|false) ;; *) die "無效的 --grant-sudo：${GRANT_SUDO}" ;; esac
    case "${INSTALL_FIREFOX}" in true|false) ;; *) die "無效的 --firefox：${INSTALL_FIREFOX}" ;; esac
    case "${ENABLE_DUMMY_AUDIO}" in true|false) ;; *) die "無效的 --audio：${ENABLE_DUMMY_AUDIO}" ;; esac
    case "${WEB_TLS}" in true|false) ;; *) die "無效的 --web-tls：${WEB_TLS}" ;; esac

    # Resolve password for non-interactive runs
    if [[ "${PASS_FROM_STDIN}" == "true" ]]; then
        IFS= read -r RDP_PASS || true
    elif [[ -n "${PASS_FILE}" ]]; then
        [[ -r "${PASS_FILE}" ]] || die "無法讀取密碼檔：${PASS_FILE}"
        IFS= read -r RDP_PASS < "${PASS_FILE}" || true
    elif [[ "${AUTO_PASS}" == "true" ]]; then
        if [[ "${CONN_MODE}" == "vnc" || "${CONN_MODE}" == "web" ]]; then
            RDP_PASS="$(generate_random_password 8)"
        else
            RDP_PASS="$(generate_random_password 14)"
        fi
    fi

    if [[ "${DRY_RUN}" != "true" ]]; then
        validate_password "${RDP_PASS}" || die "登入密碼未設定或不符合規則（至少 6 字元且不可包含冒號 :）。非互動模式請搭配 --auto-pass、--pass-stdin 或 --pass-file。"
    fi
}

main() {
    parse_args "$@"

    if [[ "${DO_UNINSTALL}" == "true" ]]; then
        require_root
        run_uninstall "${PURGE_UNINSTALL}"
        exit 0
    fi

    if [[ "${DRY_RUN}" != "true" ]]; then
        require_root
    fi

    detect_os "${FORCE_OS}"

    if [[ "${NON_INTERACTIVE}" != "true" ]]; then
        if [[ ! -t 0 ]]; then
            die "標準輸入非互動終端，請加上 --non-interactive 與對應參數執行。"
        fi
        run_interactive_wizard
    fi

    validate_all_parameters

    if [[ "${DRY_RUN}" == "true" ]]; then
        print_plan_summary
        log_ok "[DRY-RUN] 系統偵測與所有參數驗證通過，未對主機執行任何變更。"
        exit 0
    fi

    # Capture previous deployed port before overwriting config so stale rules are cleaned
    local prev_port=""
    prev_port="$(read_previous_port || true)"

    # 1. Install DVC-Fast libraries and management CLI
    install_self_files

    # 2. Configure host-level Swap (applies to both Native and Docker modes)
    setup_swap "${SWAP_SIZE_GB}"

    # 3. Deploy selected mode (Native vs Docker)
    if [[ "${DEPLOY_MODE}" == "docker" ]]; then
        deploy_docker_mode
    else
        # Stop any leftover DVC-Fast Docker container when switching to Native mode
        stop_dvc_docker_container

        setup_desktop_user "${RDP_USER}" "${RDP_PASS}" "${GRANT_SUDO}"
        setup_browser "${INSTALL_FIREFOX}"
        setup_desktop_ui "${DESKTOP_UI}" "${RDP_USER}" "${INSTALL_FIREFOX}"
        setup_dummy_audio "${ENABLE_DUMMY_AUDIO}" "${RDP_USER}"

        case "${CONN_MODE}" in
            xrdp)
                setup_conn_xrdp "${BIND_ADDR}" "${PORT}"
                ;;
            vnc)
                setup_conn_vnc "${BIND_ADDR}" "${PORT}" "${VNC_RESOLUTION}" "${DESKTOP_UI}" "${RDP_USER}" "${RDP_PASS}"
                ;;
            web)
                setup_conn_web "${BIND_ADDR}" "${PORT}" "${VNC_INTERNAL_PORT}" "${WEB_TLS}" "${VNC_RESOLUTION}" "${DESKTOP_UI}" "${RDP_USER}" "${RDP_PASS}"
                ;;
        esac
    fi

    # 4. Clean stale firewall port (on reconfigure/reinstall) and apply new rules
    if [[ -n "${prev_port}" ]] && [[ "${prev_port}" != "${PORT}" || "${BIND_ADDR}" == "127.0.0.1" ]]; then
        log_info "清理先前部署開啟的舊防火牆連接埠 (${prev_port})..."
        cleanup_firewall_port "${prev_port}"
    fi
    setup_firewall "${BIND_ADDR}" "${PORT}" "${DEPLOY_MODE}"

    # 5. Save non-secret metadata for dvc-fast management CLI
    save_config

    # 6. Verify deployment and print connection details
    verify_deployment
    print_connection_info "${RDP_PASS}"
}

main "$@"
