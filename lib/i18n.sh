#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Core Library: i18n.sh
# Zero-dependency trilingual UI engine: [1] English, [2] zh-TW, [3] zh-CN.
# ==============================================================================

if [[ -n "${_DVC_I18N_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_I18N_LOADED=1

DVC_LANG="${DVC_LANG:-}"

normalize_lang() {
    case "${1:-}" in
        1|en|EN|en-US|en_US|english)            printf "en" ;;
        2|zh-TW|zh_TW|zh-tw|tw|hant|traditional) printf "zh-TW" ;;
        3|zh-CN|zh_CN|zh-cn|cn|hans|simplified)  printf "zh-CN" ;;
        *)                                       return 1 ;;
    esac
}

lang_display_name() {
    case "${1:-en}" in
        en)    printf "English" ;;
        zh-TW) printf "繁體中文" ;;
        zh-CN) printf "简体中文" ;;
        *)     printf "English" ;;
    esac
}

# Interactive 1/2/3 language picker
prompt_select_language() {
    local save_flag="${1:-true}"

    printf "\n%b================================================================%b\n" "${C_CYAN}" "${C_NC}"
    printf "%b  Select Language / 選擇語言 / 选择语言%b\n" "${C_BOLD}${C_CYAN}" "${C_NC}"
    printf "%b================================================================%b\n" "${C_CYAN}" "${C_NC}"
    printf "  1) English\n"
    printf "  2) 繁體中文 (Traditional Chinese)\n"
    printf "  3) 简体中文 (Simplified Chinese)\n"
    printf "%b================================================================%b\n" "${C_CYAN}" "${C_NC}"

    local default_num="1"
    case "${DVC_LANG:-en}" in
        en)    default_num="1" ;;
        zh-TW) default_num="2" ;;
        zh-CN) default_num="3" ;;
    esac

    local choice=""
    while true; do
        read -r -p "Select [1-3] (default ${default_num}): " choice
        choice="${choice:-${default_num}}"
        if DVC_LANG="$(normalize_lang "${choice}")"; then
            break
        fi
        printf "%bInvalid option. Please enter 1, 2, or 3.%b\n" "${C_YELLOW}" "${C_NC}"
    done

    if [[ "${save_flag}" == "true" && "${EUID}" -eq 0 ]]; then
        save_global_config
    fi
}

# Ensure a valid language is loaded (from global config, env, or interactive prompt)
init_language() {
    local interactive_if_unset="${1:-false}"

    if [[ -n "${DVC_LANG:-}" ]]; then
        if ! DVC_LANG="$(normalize_lang "${DVC_LANG}")"; then
            DVC_LANG="en"
        fi
        return 0
    fi

    if load_global_config && [[ -n "${DVC_LANG:-}" ]]; then
        if DVC_LANG="$(normalize_lang "${DVC_LANG}")"; then
            return 0
        fi
    fi

    if [[ "${interactive_if_unset}" == "true" && -t 0 ]]; then
        prompt_select_language "true"
    else
        DVC_LANG="en"
    fi
}

# Translate a message key using the active DVC_LANG
# Usage: tr_msg <key>
tr_msg() {
    local key="$1"
    local lang="${DVC_LANG:-en}"

    case "${lang}:${key}" in
        # Banner & headers
        en:banner_sub)    printf "Lightweight Linux GUI Remote Desktop Installer & Manager" ;;
        zh-TW:banner_sub) printf "輕量級 Linux 遠端桌面一鍵部署與管理工具" ;;
        zh-CN:banner_sub) printf "轻量级 Linux 远程桌面一键部署与管理工具" ;;

        en:sys_detect)    printf "System Detection:" ;;
        zh-TW:sys_detect) printf "系統偵測結果：" ;;
        zh-CN:sys_detect) printf "系统检测结果：" ;;

        en:lbl_os)        printf "OS      " ;;
        zh-TW:lbl_os)     printf "作業系統" ;;
        zh-CN:lbl_os)     printf "操作系统" ;;

        en:lbl_mem)       printf "Memory  " ;;
        zh-TW:lbl_mem)    printf "記憶體  " ;;
        zh-CN:lbl_mem)    printf "内存    " ;;

        en:lbl_docker)    printf "Docker  " ;;
        zh-TW:lbl_docker) printf "Docker  " ;;
        zh-CN:lbl_docker) printf "Docker  " ;;

        en:docker_not_installed)    printf "Not installed (auto-installed if Docker mode is chosen)" ;;
        zh-TW:docker_not_installed) printf "未安裝（若選 Docker 模式將自動安裝）" ;;
        zh-CN:docker_not_installed) printf "未安装（若选 Docker 模式将自动安装）" ;;

        en:docker_installed)    printf "Installed" ;;
        zh-TW:docker_installed) printf "已安裝" ;;
        zh-CN:docker_installed) printf "已安装" ;;

        # Generic prompts
        en:default_lbl)    printf "default" ;;
        zh-TW:default_lbl) printf "預設" ;;
        zh-CN:default_lbl) printf "默认" ;;

        en:err_yn)    printf "Please enter y or n." ;;
        zh-TW:err_yn) printf "請輸入 y 或 n。" ;;
        zh-CN:err_yn) printf "请输入 y 或 n。" ;;

        en:err_invalid_choice)    printf "Invalid option, please try again." ;;
        zh-TW:err_invalid_choice) printf "無效選項，請重新輸入。" ;;
        zh-CN:err_invalid_choice) printf "无效选项，请重新输入。" ;;

        en:prompt_choice)    printf "Enter choice" ;;
        zh-TW:prompt_choice) printf "請輸入選項" ;;
        zh-CN:prompt_choice) printf "请输入选项" ;;

        en:press_enter)    printf "Press Enter to continue..." ;;
        zh-TW:press_enter) printf "按 Enter 鍵繼續..." ;;
        zh-CN:press_enter) printf "按 Enter 键继续..." ;;

        # Wizard steps
        en:step_mode)    printf "[Step 1/6] Choose Deployment Mode" ;;
        zh-TW:step_mode) printf "[步驟 1/6] 請選擇部署模式" ;;
        zh-CN:step_mode) printf "[步骤 1/6] 请选择部署模式" ;;

        en:mode_native_opt)    printf "Standard (Native) Mode      - Direct host install, lowest RAM footprint (best for 1-2GB VPS)" ;;
        zh-TW:mode_native_opt) printf "一般模式 (Native)            - 直接安裝於本機，最低 RAM 佔用（推薦 1-2GB 小雞 VPS）" ;;
        zh-CN:mode_native_opt) printf "一般模式 (Native)            - 直接安装于宿主机，最低 RAM 占用（推荐 1-2GB VPS）" ;;

        en:mode_docker_opt)    printf "Docker Mode (Multi-Instance) - Isolated containers, supports multiple desktops on one VPS" ;;
        zh-TW:mode_docker_opt) printf "Docker 模式（可多開）        - 容器隔離環境，支援一機建立多個獨立遠端桌面實例" ;;
        zh-CN:mode_docker_opt) printf "Docker 模式（可多开）        - 容器隔离环境，支持一机创建多个独立远程桌面实例" ;;

        en:prompt_instance_name)    printf "Instance name (lowercase letters, digits, - or _)" ;;
        zh-TW:prompt_instance_name) printf "請輸入實例名稱（小寫英文、數字、- 或 _）" ;;
        zh-CN:prompt_instance_name) printf "请输入实例名称（小写字母、数字、- 或 _）" ;;

        en:err_instance_name)    printf "Invalid instance name (must match ^[a-z0-9][a-z0-9_-]{0,23}$ and not be native/all)." ;;
        zh-TW:err_instance_name) printf "實例名稱不合法（僅限小寫英文／數字開頭、最多 24 字元，且不可為 native 或 all）。" ;;
        zh-CN:err_instance_name) printf "实例名称不合法（仅限小写字母／数字开头、最多 24 字符，且不可为 native 或 all）。" ;;

        en:warn_instance_exists)    printf "Instance already exists; overwrite/recreate it?" ;;
        zh-TW:warn_instance_exists) printf "該實例名稱已存在，是否覆蓋並重建此實例？" ;;
        zh-CN:warn_instance_exists) printf "该实例名称已存在，是否覆盖并重建此实例？" ;;

        en:step_ui)    printf "[Step 2/6] Choose Linux Desktop UI" ;;
        zh-TW:step_ui) printf "[步驟 2/6] 請選擇 Linux 圖形桌面 UI" ;;
        zh-CN:step_ui) printf "[步骤 2/6] 请选择 Linux 图形桌面 UI" ;;

        en:ui_openbox)    printf "Openbox (Minimal)     - ~120-180 MB RAM, with tint2 panel, file manager & terminal" ;;
        zh-TW:ui_openbox) printf "Openbox (極簡)        - 約 120-180 MB RAM，含 tint2 工作列、檔案管理員與終端機" ;;
        zh-CN:ui_openbox) printf "Openbox (极简)        - 约 120-180 MB RAM，含 tint2 任务栏、文件管理器与终端" ;;

        en:ui_lxde)    printf "LXDE    (Lightweight) - ~200-300 MB RAM, classic lightweight desktop (Recommended)" ;;
        zh-TW:ui_lxde) printf "LXDE    (輕量)        - 約 200-300 MB RAM，經典輕量完整桌面（推薦預設）" ;;
        zh-CN:ui_lxde) printf "LXDE    (轻量)        - 约 200-300 MB RAM，经典轻量完整桌面（推荐默认）" ;;

        en:ui_xfce4)    printf "XFCE4   (Full)        - ~350-500 MB RAM, complete modern desktop experience" ;;
        zh-TW:ui_xfce4) printf "XFCE4   (完整)        - 約 350-500 MB RAM，操作手感最完整現代" ;;
        zh-CN:ui_xfce4) printf "XFCE4   (完整)        - 约 350-500 MB RAM，操作手感最完整现代" ;;

        en:step_conn)    printf "[Step 3/6] Choose Remote Connection Protocol" ;;
        zh-TW:step_conn) printf "[步驟 3/6] 請選擇遠端連線模式" ;;
        zh-CN:step_conn) printf "[步骤 3/6] 请选择远程连接模式" ;;

        en:conn_xrdp)    printf "xRDP (Remote Desktop) - Windows mstsc / macOS Windows App (smoothest experience)" ;;
        zh-TW:conn_xrdp) printf "xRDP (遠端桌面)       - Windows 內建 mstsc / macOS Windows App 直連（流暢度最佳）" ;;
        zh-CN:conn_xrdp) printf "xRDP (远程桌面)       - Windows 内置 mstsc / macOS Windows App 直连（流畅度最佳）" ;;

        en:conn_vnc)    printf "VNC  (TigerVNC)       - TigerVNC / RealVNC viewer (lightweight & cross-platform)" ;;
        zh-TW:conn_vnc) printf "VNC  (TigerVNC)       - TigerVNC / RealVNC 用戶端直連（跨平台輕量）" ;;
        zh-CN:conn_vnc) printf "VNC  (TigerVNC)       - TigerVNC / RealVNC 客户端直连（跨平台轻量）" ;;

        en:conn_web)    printf "Web  (Browser noVNC)  - Browser access, supports Self-Signed / Domain / IP HTTPS" ;;
        zh-TW:conn_web) printf "Web  (瀏覽器桌面)     - 開瀏覽器即連，支援自簽憑證 / 真實域名 / 公網 IP 憑證 HTTPS" ;;
        zh-CN:conn_web) printf "Web  (浏览器桌面)     - 开浏览器即连，支持自签证书 / 真实域名 / 公网 IP 证书 HTTPS" ;;

        en:step_net)    printf "[Step 4/6] Configure Network, Port & HTTPS" ;;
        zh-TW:step_net) printf "[步驟 4/6] 設定監聽模式、連接埠與 HTTPS 憑證" ;;
        zh-CN:step_net) printf "[步骤 4/6] 配置监听模式、端口与 HTTPS 证书" ;;

        en:bind_public)    printf "0.0.0.0   (Public)         - Direct access via VPS IP / Domain (open cloud firewall)" ;;
        zh-TW:bind_public) printf "0.0.0.0   (公網監聽)       - 直接以 IP 或域名連線（請放行雲端安全組）" ;;
        zh-CN:bind_public) printf "0.0.0.0   (公网监听)       - 直接以 IP 或域名连接（请放行云端安全组）" ;;

        en:bind_local)    printf "127.0.0.1 (Localhost Only) - Zero public exposure, connect via SSH Tunnel (Safest)" ;;
        zh-TW:bind_local) printf "127.0.0.1 (純本機安全)     - 零公網暴露，透過 SSH Tunnel 轉發連入（最安全）" ;;
        zh-CN:bind_local) printf "127.0.0.1 (纯本地安全)     - 零公网暴露，通过 SSH Tunnel 转发连入（最安全）" ;;

        en:tls_title)    printf "Choose Web HTTPS / Certificate Mode:" ;;
        zh-TW:tls_title) printf "請選擇 Web 瀏覽器端 HTTPS 憑證模式：" ;;
        zh-CN:tls_title) printf "请选择 Web 浏览器端 HTTPS 证书模式：" ;;

        en:tls_selfsigned)    printf "Self-Signed HTTPS           - Instant setup on any port/IP (browser shows 1-time warning)" ;;
        zh-TW:tls_selfsigned) printf "自簽憑證 HTTPS              - 免域名免 80 埠即開即用（首次需於瀏覽器點選繼續前往）" ;;
        zh-CN:tls_selfsigned) printf "自签证书 HTTPS              - 免域名免 80 端口即开即用（首次需在浏览器点击继续前往）" ;;

        en:tls_domain)    printf "Real Domain (Caddy Auto TLS) - Free Let's Encrypt cert via Caddy (requires DNS A + Port 80)" ;;
        zh-TW:tls_domain) printf "真實域名自動 HTTPS (Caddy)  - 自動簽發 Let's Encrypt 正式憑證（需域名指向本機並放行 80 埠）" ;;
        zh-CN:tls_domain) printf "真实域名自动 HTTPS (Caddy)  - 自动签发 Let's Encrypt 正式证书（需域名指向本机并放行 80 端口）" ;;

        en:tls_ipcert)    printf "Public IP Cert (Caddy ACME) - Let's Encrypt 6-day IP cert auto-renewed by Caddy (needs Port 80)" ;;
        zh-TW:tls_ipcert) printf "公網 IP 正式憑證 (Caddy)    - 自動申請 Let's Encrypt 短期 IP 憑證並自動續簽（需放行 80 埠）" ;;
        zh-CN:tls_ipcert) printf "公网 IP 正式证书 (Caddy)    - 自动申请 Let's Encrypt 短期 IP 证书并自动续签（需放行 80 端口）" ;;

        en:tls_none)    printf "Plain HTTP (No TLS)         - Recommended only for 127.0.0.1 SSH Tunnel or external proxy" ;;
        zh-TW:tls_none) printf "純 HTTP（無加密）           - 僅建議於 127.0.0.1 SSH 通道或外接反向代理時使用" ;;
        zh-CN:tls_none) printf "纯 HTTP（无加密）           - 仅建议在 127.0.0.1 SSH 隧道或外接反向代理时使用" ;;

        en:prompt_domain)    printf "Enter your domain name (e.g. desk.example.com)" ;;
        zh-TW:prompt_domain) printf "請輸入已指向本機的域名（例如 desk.example.com）" ;;
        zh-CN:prompt_domain) printf "请输入已指向本机的域名（例如 desk.example.com）" ;;

        en:err_domain)    printf "Invalid domain format." ;;
        zh-TW:err_domain) printf "域名格式不正確，請重新輸入。" ;;
        zh-CN:err_domain) printf "域名格式不正确，请重新输入。" ;;

        en:prompt_ip_cert)    printf "Public IPv4 address for IP certificate" ;;
        zh-TW:prompt_ip_cert) printf "請確認要簽發憑證的公網 IPv4 位址" ;;
        zh-CN:prompt_ip_cert) printf "请确认要签发证书的公网 IPv4 地址" ;;

        en:err_ipv4)    printf "Invalid IPv4 address." ;;
        zh-TW:err_ipv4) printf "IPv4 位址格式不正確。" ;;
        zh-CN:err_ipv4) printf "IPv4 地址格式不正确。" ;;

        en:prompt_port)    printf "Custom port (1024-65535; 443 also allowed for Caddy HTTPS)" ;;
        zh-TW:prompt_port) printf "請輸入連接埠（1024-65535；Caddy HTTPS 亦可填 443）" ;;
        zh-CN:prompt_port) printf "请输入端口（1024-65535；Caddy HTTPS 也可填 443）" ;;

        en:err_port)    printf "Invalid port number." ;;
        zh-TW:err_port) printf "埠號無效，請重新輸入。" ;;
        zh-CN:err_port) printf "端口号无效，请重新输入。" ;;

        en:warn_port_used)    printf "Port is already in use by another service or instance. Continue anyway?" ;;
        zh-TW:warn_port_used) printf "此埠號目前已被其他服務或實例佔用，是否仍要使用？" ;;
        zh-CN:warn_port_used) printf "该端口目前已被其他服务或实例占用，是否仍要使用？" ;;

        en:prompt_res)    printf "Initial desktop resolution (e.g. 1280x720 / 1920x1080)" ;;
        zh-TW:prompt_res) printf "初始桌面解析度（例如 1280x720 / 1920x1080）" ;;
        zh-CN:prompt_res) printf "初始桌面分辨率（例如 1280x720 / 1920x1080）" ;;

        en:err_res)    printf "Invalid resolution format (example: 1280x720)." ;;
        zh-TW:err_res) printf "解析度格式不正確（範例：1280x720）。" ;;
        zh-CN:err_res) printf "分辨率格式不正确（示例：1280x720）。" ;;

        en:step_cred)    printf "[Step 5/6] Configure Desktop Account & Password" ;;
        zh-TW:step_cred) printf "[步驟 5/6] 設定桌面登入帳號與密碼" ;;
        zh-CN:step_cred) printf "[步骤 5/6] 配置桌面登录账号与密码" ;;

        en:prompt_user)    printf "Desktop username (non-root)" ;;
        zh-TW:prompt_user) printf "遠端桌面使用者名稱（不可為 root）" ;;
        zh-CN:prompt_user) printf "远程桌面用户名（不可为 root）" ;;

        en:err_user)    printf "Invalid username (lowercase start, digits, _ or -, cannot be root)." ;;
        zh-TW:err_user) printf "帳號名稱不合法（僅限小寫英文開頭、數字、_ 與 -，且不可為 root）。" ;;
        zh-CN:err_user) printf "用户名不合法（仅限小写字母开头、数字、_ 与 -，且不可为 root）。" ;;

        en:warn_vnc_8char)    printf "Note: Standard VNC (VncAuth) evaluates only the first 8 characters of the password." ;;
        zh-TW:warn_vnc_8char) printf "注意：標準 VNC (VncAuth) 密碼協定僅驗證前 8 個字元。" ;;
        zh-CN:warn_vnc_8char) printf "注意：标准 VNC (VncAuth) 密码协议仅验证前 8 个字符。" ;;

        en:prompt_auto_pass)    printf "Auto-generate a strong random password?" ;;
        zh-TW:prompt_auto_pass) printf "是否自動產生隨機強密碼？" ;;
        zh-CN:prompt_auto_pass) printf "是否自动生成随机强密码？" ;;

        en:ok_auto_pass)    printf "Random strong password generated (will be shown after deployment)." ;;
        zh-TW:ok_auto_pass) printf "已產生隨機安全密碼（將於部署完成畫面顯示）。" ;;
        zh-CN:ok_auto_pass) printf "已生成随机安全密码（将在部署完成界面显示）。" ;;

        en:prompt_pass1)    printf "Enter password (min 6 chars, no colon :): " ;;
        zh-TW:prompt_pass1) printf "請輸入登入密碼（至少 6 字元，不含冒號 :）: " ;;
        zh-CN:prompt_pass1) printf "请输入登录密码（至少 6 字符，不含冒号 :）: " ;;

        en:prompt_pass2)    printf "Confirm password: " ;;
        zh-TW:prompt_pass2) printf "請再次輸入密碼確認: " ;;
        zh-CN:prompt_pass2) printf "请再次输入密码确认: " ;;

        en:err_pass_invalid)    printf "Password must be at least 6 characters and contain no colon (:)." ;;
        zh-TW:err_pass_invalid) printf "密碼至少需 6 字元且不可包含冒號 (:)。" ;;
        zh-CN:err_pass_invalid) printf "密码至少需 6 字符且不可包含冒号 (:)。" ;;

        en:err_pass_mismatch)    printf "Passwords do not match, please retry." ;;
        zh-TW:err_pass_mismatch) printf "兩次輸入的密碼不一致，請重試。" ;;
        zh-CN:err_pass_mismatch) printf "两次输入的密码不一致，请重试。" ;;

        en:prompt_sudo)    printf "Grant sudo privilege to desktop user? (recommended: n)" ;;
        zh-TW:prompt_sudo) printf "是否賦予桌面帳號 sudo 權限？（基於最小權限原則建議選 n）" ;;
        zh-CN:prompt_sudo) printf "是否赋予桌面账号 sudo 权限？（基于最小权限原则建议选 n）" ;;

        en:step_extras)    printf "[Step 6/6] System & Optional Components" ;;
        zh-TW:step_extras) printf "[步驟 6/6] 系統與附屬元件設定" ;;
        zh-CN:step_extras) printf "[步骤 6/6] 系统与附属组件配置" ;;

        en:prompt_swap)    printf "Target host Swap size in GB (0 to skip)" ;;
        zh-TW:prompt_swap) printf "目標虛擬記憶體 Swap 大小 (GB，輸入 0 代表略過)" ;;
        zh-CN:prompt_swap) printf "目标虚拟内存 Swap 大小 (GB，输入 0 代表跳过)" ;;

        en:err_swap)    printf "Please enter an integer between 0 and 64." ;;
        zh-TW:err_swap) printf "請輸入 0～64 之間的整數。" ;;
        zh-CN:err_swap) printf "请输入 0～64 之间的整数。" ;;

        en:prompt_firefox)    printf "Install native .deb Mozilla Firefox (blocking Ubuntu Snap)?" ;;
        zh-TW:prompt_firefox) printf "是否安裝 Mozilla 原生 .deb 版 Firefox（避開 Snap）？" ;;
        zh-CN:prompt_firefox) printf "是否安装 Mozilla 原生 .deb 版 Firefox（避开 Snap）？" ;;

        en:prompt_audio)    printf "Configure headless virtual audio sink (Dummy Audio)?" ;;
        zh-TW:prompt_audio) printf "是否配置無音效卡虛擬音訊裝置 (Dummy Audio)？" ;;
        zh-CN:prompt_audio) printf "是否配置无声卡虚拟音频设备 (Dummy Audio)？" ;;

        en:plan_title)    printf "Review Your DVC-Fast Deployment Plan:" ;;
        zh-TW:plan_title) printf "請確認您的 DVC-Fast 部署設定：" ;;
        zh-CN:plan_title) printf "请确认您的 DVC-Fast 部署配置：" ;;

        en:prompt_confirm_deploy)    printf "Start deployment? [Y=Start / r=Reconfigure / n=Cancel] (default Y): " ;;
        zh-TW:prompt_confirm_deploy) printf "確認開始部署？[Y=開始 / r=重新設定 / n=取消] (預設 Y): " ;;
        zh-CN:prompt_confirm_deploy) printf "确认开始部署？[Y=开始 / r=重新配置 / n=取消] (默认 Y): " ;;

        en:cancelled)    printf "Operation cancelled." ;;
        zh-TW:cancelled) printf "已取消操作。" ;;
        zh-CN:cancelled) printf "已取消操作。" ;;

        # Main SSH Control Panel (DVC-Fast)
        en:panel_title)    printf "DVC-Fast SSH Control Panel" ;;
        zh-TW:panel_title) printf "DVC-Fast SSH 互動控制面板" ;;
        zh-CN:panel_title) printf "DVC-Fast SSH 交互控制面板" ;;

        en:mode_none)    printf "Not Installed" ;;
        zh-TW:mode_none) printf "尚未部署" ;;
        zh-CN:mode_none) printf "尚未部署" ;;

        en:mode_native_lbl)    printf "Standard Mode (Native)" ;;
        zh-TW:mode_native_lbl) printf "一般模式 (Native)" ;;
        zh-CN:mode_native_lbl) printf "一般模式 (Native)" ;;

        en:mode_docker_lbl)    printf "Docker Mode (Multi-Instance)" ;;
        zh-TW:mode_docker_lbl) printf "Docker 模式（可多開）" ;;
        zh-CN:mode_docker_lbl) printf "Docker 模式（可多开）" ;;

        en:state_running)    printf "Running" ;;
        zh-TW:state_running) printf "運行中" ;;
        zh-CN:state_running) printf "运行中" ;;

        en:state_stopped)    printf "Stopped" ;;
        zh-TW:state_stopped) printf "已停止" ;;
        zh-CN:state_stopped) printf "已停止" ;;

        en:menu_deploy_native)    printf "Quick Install — Standard Mode (Native)" ;;
        zh-TW:menu_deploy_native) printf "快速安裝 — 一般模式 (Native)" ;;
        zh-CN:menu_deploy_native) printf "快速安装 — 一般模式 (Native)" ;;

        en:menu_deploy_docker)    printf "Quick Install — Docker Mode (Multi-Instance)" ;;
        zh-TW:menu_deploy_docker) printf "快速安裝 — Docker 模式（可多開）" ;;
        zh-CN:menu_deploy_docker) printf "快速安装 — Docker 模式（可多开）" ;;

        en:menu_create_inst)    printf "Quick Create New Instance (Docker)" ;;
        zh-TW:menu_create_inst) printf "快速建立新機（新增 Docker 實例）" ;;
        zh-CN:menu_create_inst) printf "快速创建新机（新增 Docker 实例）" ;;

        en:menu_switch_inst)    printf "Switch Active Instance" ;;
        zh-TW:menu_switch_inst) printf "切換不同主機（選擇目前管理實例）" ;;
        zh-CN:menu_switch_inst) printf "切换不同主机（选择当前管理实例）" ;;

        en:menu_manage_inst)    printf "Manage Online Host & Modify Settings" ;;
        zh-TW:menu_manage_inst) printf "管理在線主機與參數修改" ;;
        zh-CN:menu_manage_inst) printf "管理在线主机与参数修改" ;;

        en:menu_list_inst)    printf "List All Hosts & Connection Info" ;;
        zh-TW:menu_list_inst) printf "列出所有主機與連線資訊" ;;
        zh-CN:menu_list_inst) printf "列出所有主机与连接信息" ;;

        en:menu_status_conn)    printf "View Host Status & Connection Info" ;;
        zh-TW:menu_status_conn) printf "查看主機狀態與連線資訊" ;;
        zh-CN:menu_status_conn) printf "查看主机状态与连接信息" ;;

        en:menu_reconfig_native)    printf "Reinstall / Switch UI or Protocol (Native)" ;;
        zh-TW:menu_reconfig_native) printf "重新部署／切換桌面 UI 或連線協定" ;;
        zh-CN:menu_reconfig_native) printf "重新部署／切换桌面 UI 或连接协议" ;;

        en:menu_to_docker)    printf "Switch to Docker Mode (Multi-Instance)" ;;
        zh-TW:menu_to_docker) printf "切換至 Docker 模式（可多開）" ;;
        zh-CN:menu_to_docker) printf "切换至 Docker 模式（可多开）" ;;

        en:menu_to_native)    printf "Switch to Standard Mode (Native)" ;;
        zh-TW:menu_to_native) printf "切換至一般模式 (Native)" ;;
        zh-CN:menu_to_native) printf "切换至一般模式 (Native)" ;;

        en:menu_clean)    printf "Clean Data / Cache / Uninstall" ;;
        zh-TW:menu_clean) printf "清除資料／快取／卸載" ;;
        zh-CN:menu_clean) printf "清除数据／缓存／卸载" ;;

        en:menu_update)    printf "Check & Update DVC-Fast" ;;
        zh-TW:menu_update) printf "檢查並更新 DVC-Fast" ;;
        zh-CN:menu_update) printf "检查并更新 DVC-Fast" ;;

        en:menu_lang)    printf "Change Language (EN / 繁中 / 简中)" ;;
        zh-TW:menu_lang) printf "更改語言 (EN / 繁中 / 简中)" ;;
        zh-CN:menu_lang) printf "更改语言 (EN / 繁中 / 简中)" ;;

        en:menu_exit)    printf "Exit" ;;
        zh-TW:menu_exit) printf "離開" ;;
        zh-CN:menu_exit) printf "退出" ;;

        en:menu_back)    printf "Back to Main Menu" ;;
        zh-TW:menu_back) printf "返回主選單" ;;
        zh-CN:menu_back) printf "返回主菜单" ;;

        # Manage Host submenu
        en:sub_manage_title)    printf "Manage Host & Modify Settings" ;;
        zh-TW:sub_manage_title) printf "管理在線主機與參數修改" ;;
        zh-CN:sub_manage_title) printf "管理在线主机与参数修改" ;;

        en:sub_status)    printf "View Detailed Status & Connection Info" ;;
        zh-TW:sub_status) printf "查看詳細狀態、監聽埠與連線資訊" ;;
        zh-CN:sub_status) printf "查看详细状态、监听端口与连接信息" ;;

        en:sub_start)    printf "Start Host Service" ;;
        zh-TW:sub_start) printf "啟動主機服務" ;;
        zh-CN:sub_start) printf "启动主机服务" ;;

        en:sub_stop)    printf "Stop Host Service" ;;
        zh-TW:sub_stop) printf "停止主機服務" ;;
        zh-CN:sub_stop) printf "停止主机服务" ;;

        en:sub_restart)    printf "Restart Host Service" ;;
        zh-TW:sub_restart) printf "重新啟動主機服務" ;;
        zh-CN:sub_restart) printf "重新启动主机服务" ;;

        en:sub_reset)    printf "Force Reset Frozen Desktop Session" ;;
        zh-TW:sub_reset) printf "強制重置卡死的桌面工作階段" ;;
        zh-CN:sub_reset) printf "强制重置卡死的桌面会话" ;;

        en:sub_firefox)    printf "Fix Firefox Hang & Clear .parentlock" ;;
        zh-TW:sub_firefox) printf "強制清理 Firefox 卡死與 Profile 鎖定檔" ;;
        zh-CN:sub_firefox) printf "强制清理 Firefox 卡死与 Profile 锁定文件" ;;

        en:sub_passwd)    printf "Change Desktop Login Password" ;;
        zh-TW:sub_passwd) printf "修改桌面登入密碼" ;;
        zh-CN:sub_passwd) printf "修改桌面登录密码" ;;

        en:sub_network)    printf "Modify Port / Bind Address / Web HTTPS Mode" ;;
        zh-TW:sub_network) printf "修改連接埠、監聽模式或 Web HTTPS 憑證" ;;
        zh-CN:sub_network) printf "修改端口、监听模式或 Web HTTPS 证书" ;;

        en:sub_logs)    printf "View Recent Service Logs" ;;
        zh-TW:sub_logs) printf "查看最近服務日誌" ;;
        zh-CN:sub_logs) printf "查看最近服务日志" ;;

        en:sub_delete_inst)    printf "Delete This Docker Instance" ;;
        zh-TW:sub_delete_inst) printf "刪除此 Docker 主機實例" ;;
        zh-CN:sub_delete_inst) printf "删除此 Docker 主机实例" ;;

        # Clean Data submenu
        en:clean_title)    printf "Clean Data & Uninstall" ;;
        zh-TW:clean_title) printf "清除資料與卸載管理" ;;
        zh-CN:clean_title) printf "清除数据与卸载管理" ;;

        en:clean_ff)    printf "Clean Firefox Locks & Cache (Selected Host)" ;;
        zh-TW:clean_ff) printf "清理目前主機的 Firefox 鎖定檔與快取" ;;
        zh-CN:clean_ff) printf "清理当前主机的 Firefox 锁定文件与缓存" ;;

        en:clean_docker_prune)    printf "Prune Unused Docker Images & Build Cache" ;;
        zh-TW:clean_docker_prune) printf "清理未使用的 Docker 映像與建置快取（釋放磁碟）" ;;
        zh-CN:clean_docker_prune) printf "清理未使用的 Docker 镜像与构建缓存（释放磁盘）" ;;

        en:clean_inst_data)    printf "Delete Selected Docker Instance & Its Data" ;;
        zh-TW:clean_inst_data) printf "刪除目前選中 Docker 實例與其持久化資料" ;;
        zh-CN:clean_inst_data) printf "删除当前选中 Docker 实例及其持久化数据" ;;

        en:clean_uninstall_keep)    printf "Uninstall DVC-Fast (Keep User Home Data)" ;;
        zh-TW:clean_uninstall_keep) printf "卸載 DVC-Fast（保留使用者家目錄資料）" ;;
        zh-CN:clean_uninstall_keep) printf "卸载 DVC-Fast（保留用户家目录数据）" ;;

        en:clean_uninstall_purge)    printf "Full Purge Uninstall (Delete All Containers & Data)" ;;
        zh-TW:clean_uninstall_purge) printf "徹底清除並卸載 DVC-Fast（刪除所有實例與資料）" ;;
        zh-CN:clean_uninstall_purge) printf "彻底清除并卸载 DVC-Fast（删除所有实例与数据）" ;;

        *)
            # Fallback to English if a specific locale entry is missing
            if [[ "${lang}" != "en" ]]; then
                DVC_LANG="en" tr_msg "${key}"
            else
                printf "%s" "${key}"
            fi
            ;;
    esac
}
