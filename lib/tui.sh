#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Core Library: tui.sh
# Zero-dependency pure terminal interactive wizard.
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

 Linux 輕量級遠端桌面一鍵部署工具
================================================================
EOF
    printf "%b\n" "${C_NC}"
}

print_system_summary() {
    local ram_mb swap_mb docker_state
    ram_mb="$(get_total_ram_mb)"
    swap_mb="$(get_total_swap_mb)"
    if command -v docker >/dev/null 2>&1; then
        docker_state="已安裝 ($(docker --version 2>/dev/null | awk '{print $3}' | tr -d ','))"
    else
        docker_state="未安裝（若選 Docker 模式將自動安裝）"
    fi

    printf "%b系統偵測結果：%b\n" "${C_BOLD}" "${C_NC}"
    printf "  作業系統 : %s (%s)\n" "${HOST_OS_PRETTY}" "${HOST_ARCH}"
    printf "  記憶體   : %s MB RAM / %s MB Swap\n" "${ram_mb}" "${swap_mb}"
    printf "  Docker   : %s\n\n" "${docker_state}"
}

# Prompt for text input with an optional default value
prompt_input() {
    local label="$1"
    local default_val="$2"
    local input=""
    if [[ -n "${default_val}" ]]; then
        read -r -p "${label} [預設: ${default_val}]: " input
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
            *) printf "%b請輸入 y 或 n。%b\n" "${C_YELLOW}" "${C_NC}" ;;
        esac
    done
}

# Step 1: Select deployment mode
tui_select_deploy_mode() {
    printf "%b[步驟 1/6] 請選擇部署模式（唯一差別為是否執行於 Docker 容器內）%b\n" "${C_BOLD}${C_CYAN}" "${C_NC}"
    printf "  1) %b原生模式 (Native)%b  - 直接安裝於本機系統，最低 RAM 佔用（推薦 1-2GB 小雞 VPS）\n" "${C_BOLD}" "${C_NC}"
    printf "  2) %bDocker 模式%b       - 容器隔離環境，不汙染宿主機，方便重置與重建（建議 2GB+ VPS）\n" "${C_BOLD}" "${C_NC}"

    local choice
    while true; do
        read -r -p "請輸入選項 [1-2] (預設 1): " choice
        choice="${choice:-1}"
        case "${choice}" in
            1) DEPLOY_MODE="native"; return 0 ;;
            2) DEPLOY_MODE="docker"; return 0 ;;
            *) log_warn "無效選項，請輸入 1 或 2。" ;;
        esac
    done
}

# Step 2: Select desktop UI
tui_select_desktop_ui() {
    printf "\n%b[步驟 2/6] 請選擇 Linux 圖形桌面 UI%b\n" "${C_BOLD}${C_CYAN}" "${C_NC}"
    printf "  1) %bOpenbox (極簡)%b  - 約 120-180 MB RAM，含 tint2 工作列、檔案管理員與終端機\n" "${C_BOLD}" "${C_NC}"
    printf "  2) %bLXDE    (輕量)%b  - 約 200-300 MB RAM，經典輕量完整桌面（推薦預設）\n" "${C_BOLD}" "${C_NC}"
    printf "  3) %bXFCE4   (完整)%b  - 約 350-500 MB RAM，操作手感最完整現代\n" "${C_BOLD}" "${C_NC}"

    local choice
    while true; do
        read -r -p "請輸入選項 [1-3] (預設 2): " choice
        choice="${choice:-2}"
        case "${choice}" in
            1) DESKTOP_UI="openbox"; return 0 ;;
            2) DESKTOP_UI="lxde"; return 0 ;;
            3) DESKTOP_UI="xfce4"; return 0 ;;
            *) log_warn "無效選項，請輸入 1、2 或 3。" ;;
        esac
    done
}

# Step 3: Select connection protocol
tui_select_conn_mode() {
    printf "\n%b[步驟 3/6] 請選擇遠端連線模式%b\n" "${C_BOLD}${C_CYAN}" "${C_NC}"
    printf "  1) %bxRDP (遠端桌面)%b     - Windows 內建 mstsc / macOS Windows App 直連（流暢度最佳）\n" "${C_BOLD}" "${C_NC}"
    printf "  2) %bVNC  (TigerVNC)%b     - TigerVNC / RealVNC 用戶端直連（跨平台輕量）\n" "${C_BOLD}" "${C_NC}"
    printf "  3) %bWeb  (瀏覽器桌面)%b   - noVNC + websockify，免裝軟體開瀏覽器即連（支援自簽 HTTPS）\n" "${C_BOLD}" "${C_NC}"

    local choice
    while true; do
        read -r -p "請輸入選項 [1-3] (預設 1): " choice
        choice="${choice:-1}"
        case "${choice}" in
            1) CONN_MODE="xrdp"; return 0 ;;
            2) CONN_MODE="vnc"; return 0 ;;
            3) CONN_MODE="web"; return 0 ;;
            *) log_warn "無效選項，請輸入 1、2 或 3。" ;;
        esac
    done
}

# Step 4: Configure network binding, port, TLS, and resolution
tui_select_network() {
    printf "\n%b[步驟 4/6] 設定監聽模式與連接埠 (Port)%b\n" "${C_BOLD}${C_CYAN}" "${C_NC}"
    printf "  1) %b0.0.0.0   (公網監聽)%b - 直接以 VPS IP:埠號 連線（需放行雲端安全組）\n" "${C_BOLD}" "${C_NC}"
    printf "  2) %b127.0.0.1 (純本機安全)%b - 零公網暴露，透過 SSH Tunnel 轉發連入（最安全）\n" "${C_BOLD}" "${C_NC}"

    local choice
    while true; do
        read -r -p "請輸入監聽模式 [1-2] (預設 1): " choice
        choice="${choice:-1}"
        case "${choice}" in
            1) BIND_ADDR="0.0.0.0"; break ;;
            2) BIND_ADDR="127.0.0.1"; break ;;
            *) log_warn "無效選項，請輸入 1 或 2。" ;;
        esac
    done

    local default_port
    default_port="$(default_port_for_conn "${CONN_MODE}")"
    while true; do
        PORT="$(prompt_input "請輸入自訂連接埠 (1024-65535)" "${default_port}")"
        if ! validate_port "${PORT}"; then
            log_warn "埠號必須為 1024～65535 之間的數字。"
            continue
        fi
        if is_port_in_use "${PORT}"; then
            log_warn "偵測到埠號 ${PORT} 目前已被其他程式佔用。"
            if prompt_yes_no "是否仍要使用此埠號（例如覆蓋既有 DVC-Fast 部署）？" "n"; then
                break
            fi
            continue
        fi
        break
    done

    if [[ "${CONN_MODE}" == "web" ]]; then
        local default_tls="y"
        [[ "${BIND_ADDR}" == "127.0.0.1" ]] && default_tls="n"
        if prompt_yes_no "是否為瀏覽器遠端桌面啟用自動自簽 HTTPS/TLS 加密？" "${default_tls}"; then
            WEB_TLS="true"
        else
            WEB_TLS="false"
        fi
    else
        WEB_TLS="false"
    fi

    if [[ "${CONN_MODE}" == "vnc" || "${CONN_MODE}" == "web" ]]; then
        printf "  解析度預設為 1280x720（連線後亦支援動態視窗縮放）\n"
        while true; do
            VNC_RESOLUTION="$(prompt_input "初始桌面解析度 (例如 1280x720 / 1366x768 / 1920x1080)" "1280x720")"
            if validate_resolution "${VNC_RESOLUTION}"; then
                break
            fi
            log_warn "解析度格式不正確，請輸入如 1280x720。"
        done
    fi
}

# Step 5: Configure desktop user account and credentials
tui_select_credentials() {
    printf "\n%b[步驟 5/6] 設定桌面登入帳號與密碼%b\n" "${C_BOLD}${C_CYAN}" "${C_NC}"

    while true; do
        RDP_USER="$(prompt_input "遠端桌面使用者名稱（不可為 root）" "dvcuser")"
        if validate_username "${RDP_USER}"; then
            break
        fi
        log_warn "帳號名稱不合法（僅允許小寫英文開頭、數字、_ 與 -，且不可為 root）。"
    done

    if [[ "${CONN_MODE}" == "vnc" || "${CONN_MODE}" == "web" ]]; then
        log_warn "注意：標準 VNC (VncAuth) 密碼協定僅取前 8 個字元有效，建議使用 8 字元強密碼。"
    fi

    if prompt_yes_no "是否自動產生隨機強密碼？" "y"; then
        if [[ "${CONN_MODE}" == "vnc" || "${CONN_MODE}" == "web" ]]; then
            RDP_PASS="$(generate_random_password 8)"
        else
            RDP_PASS="$(generate_random_password 14)"
        fi
        log_ok "已產生隨機安全密碼（將於部署完成畫面顯示）。"
    else
        local p1="" p2=""
        while true; do
            read -r -s -p "請輸入登入密碼（至少 6 字元，不含冒號 :）: " p1
            printf "\n"
            if ! validate_password "${p1}"; then
                log_warn "密碼至少需 6 字元且不可包含冒號 (:)。"
                continue
            fi
            read -r -s -p "請再次輸入密碼確認: " p2
            printf "\n"
            if [[ "${p1}" != "${p2}" ]]; then
                log_warn "兩次輸入的密碼不一致，請重試。"
                continue
            fi
            RDP_PASS="${p1}"
            break
        done
    fi

    if prompt_yes_no "是否賦予 ${RDP_USER} 帳號 sudo 權限？（基於最小權限原則建議選 n）" "n"; then
        GRANT_SUDO="true"
    else
        GRANT_SUDO="false"
    fi
}

# Step 6: Configure Swap, Firefox, and Dummy Audio
tui_select_extras() {
    printf "\n%b[步驟 6/6] 系統與附屬元件設定%b\n" "${C_BOLD}${C_CYAN}" "${C_NC}"

    local rec_swap
    rec_swap="$(get_recommended_swap_gb)"
    while true; do
        SWAP_SIZE_GB="$(prompt_input "目標虛擬記憶體 Swap 大小 (GB，輸入 0 代表略過)" "${rec_swap}")"
        if validate_swap_gb "${SWAP_SIZE_GB}"; then
            break
        fi
        log_warn "請輸入 0～64 之間的整數。"
    done

    if prompt_yes_no "是否安裝 Mozilla 原生 .deb 版繁體中文 Firefox（避開 Snap）？" "y"; then
        INSTALL_FIREFOX="true"
    else
        INSTALL_FIREFOX="false"
    fi

    if prompt_yes_no "是否配置無音效卡虛擬音訊裝置 (Dummy Audio，提升網頁語音穩定度)？" "y"; then
        ENABLE_DUMMY_AUDIO="true"
    else
        ENABLE_DUMMY_AUDIO="false"
    fi
}

print_plan_summary() {
    printf "\n%b================================================================%b\n" "${C_GREEN}" "${C_NC}"
    printf "%b 請確認您的 DVC-Fast 部署設定：%b\n" "${C_BOLD}${C_GREEN}" "${C_NC}"
    printf "%b================================================================%b\n" "${C_GREEN}" "${C_NC}"
    printf "  部署模式       : %b%s%b\n" "${C_YELLOW}" "${DEPLOY_MODE}" "${C_NC}"
    printf "  圖形桌面 UI    : %b%s%b\n" "${C_YELLOW}" "${DESKTOP_UI}" "${C_NC}"
    printf "  遠端連線協定   : %b%s%b\n" "${C_YELLOW}" "${CONN_MODE}" "${C_NC}"
    printf "  監聽位址與埠號 : %b%s:%s%b\n" "${C_YELLOW}" "${BIND_ADDR}" "${PORT}" "${C_NC}"
    if [[ "${CONN_MODE}" == "web" ]]; then
        printf "  Web 自簽 HTTPS : %b%s%b\n" "${C_YELLOW}" "${WEB_TLS}" "${C_NC}"
    fi
    if [[ "${CONN_MODE}" == "vnc" || "${CONN_MODE}" == "web" ]]; then
        printf "  初始解析度     : %b%s%b\n" "${C_YELLOW}" "${VNC_RESOLUTION}" "${C_NC}"
    fi
    printf "  桌面使用者帳號 : %b%s%b (sudo: %s)\n" "${C_YELLOW}" "${RDP_USER}" "${C_NC}" "${GRANT_SUDO}"
    printf "  虛擬記憶體 Swap: %b%s GB%b\n" "${C_YELLOW}" "${SWAP_SIZE_GB}" "${C_NC}"
    printf "  原生 Firefox   : %b%s%b\n" "${C_YELLOW}" "${INSTALL_FIREFOX}" "${C_NC}"
    printf "  虛擬音訊裝置   : %b%s%b\n" "${C_YELLOW}" "${ENABLE_DUMMY_AUDIO}" "${C_NC}"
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
            read -r -p "確認開始部署？[Y=開始 / r=重新設定 / n=取消] (預設 Y): " confirm
            confirm="${confirm:-y}"
            case "${confirm,,}" in
                y|yes) return 0 ;;
                r|retry) printf "\n"; break ;;
                n|no) log_info "已取消部署。"; exit 0 ;;
                *) log_warn "請輸入 y、r 或 n。" ;;
            esac
        done
    done
}
