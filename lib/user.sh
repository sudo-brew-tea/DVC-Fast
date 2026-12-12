#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: user.sh
# Manages non-root desktop user account, password, and minimal sudo privileges.
# ==============================================================================

if [[ -n "${_DVC_USER_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_USER_LOADED=1

setup_desktop_user() {
    local username="$1"
    local password="$2"
    local grant_sudo="${3:-false}"

    log_step "設定桌面專用帳號 [${username}]"

    if id "${username}" &>/dev/null; then
        log_info "使用者 ${username} 已存在，更新密碼與權限設定..."
    else
        useradd -m -s /bin/bash "${username}"
        log_ok "已建立系統使用者 ${username}。"
    fi

    # Apply password via stdin to prevent leaking in process arguments
    printf '%s:%s\n' "${username}" "${password}" | chpasswd

    if [[ "${grant_sudo}" == "true" ]]; then
        # Install sudo if missing on minimal images
        if ! getent group sudo >/dev/null 2>&1; then
            apt_update_once
            apt-get install "${APT_OPTS[@]}" sudo
        fi
        usermod -aG sudo "${username}"
        log_warn "已依設定賦予 ${username} sudo 管理員權限。"
    else
        if getent group sudo >/dev/null 2>&1; then
            gpasswd -d "${username}" sudo >/dev/null 2>&1 || true
        fi
        log_ok "帳號 ${username} 設定完成（最小權限，無 sudo）。"
    fi
}

get_user_home() {
    local username="$1"
    getent passwd "${username}" | cut -d: -f6
}

get_user_group() {
    local username="$1"
    id -gn "${username}"
}
