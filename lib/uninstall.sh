#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: uninstall.sh
# Cleanly removes Native or Docker DVC-Fast deployment, services, and metadata.
# ==============================================================================

if [[ -n "${_DVC_UNINSTALL_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_UNINSTALL_LOADED=1

# Stop and remove any running or stopped DVC-Fast Docker container
stop_dvc_docker_container() {
    if ! command -v docker >/dev/null 2>&1; then
        return 0
    fi

    if [[ -f "${DVC_DOCKER_DIR}/docker-compose.yml" ]]; then
        log_info "停止並移除既有 DVC-Fast Docker 容器..."
        docker compose -f "${DVC_DOCKER_DIR}/docker-compose.yml" down >/dev/null 2>&1 || true
    else
        local existing_containers
        existing_containers="$(docker ps -a --format '{{.Names}}' 2>/dev/null || true)"
        if grep -Fxq 'dvc-fast' <<< "${existing_containers}"; then
            log_info "停止並移除既有 DVC-Fast Docker 容器..."
            docker rm -f dvc-fast >/dev/null 2>&1 || true
        fi
    fi
}

run_uninstall() {
    local purge_data="${1:-false}"

    log_step "開始卸載 DVC-Fast"

    local old_port=""
    local old_mode=""
    if load_config; then
        old_port="${PORT:-}"
        old_mode="${DEPLOY_MODE:-}"
    fi

    # 1. Stop and remove Docker container (and local image on full uninstall)
    if command -v docker >/dev/null 2>&1; then
        if [[ -f "${DVC_DOCKER_DIR}/docker-compose.yml" ]]; then
            log_info "停止並移除 Docker 容器與網路..."
            docker compose -f "${DVC_DOCKER_DIR}/docker-compose.yml" down --rmi local >/dev/null 2>&1 || true
        else
            local existing_containers
            existing_containers="$(docker ps -a --format '{{.Names}}' 2>/dev/null || true)"
            if grep -Fxq 'dvc-fast' <<< "${existing_containers}"; then
                docker rm -f dvc-fast >/dev/null 2>&1 || true
            fi
        fi
    fi

    # 2. Stop and disable Native services
    local svc
    for svc in dvc-novnc.service dvc-vnc.service; do
        if unit_exists "${svc}"; then
            systemctl disable --now "${svc}" >/dev/null 2>&1 || true
        fi
        rm -f "/etc/systemd/system/${svc}"
    done
    if command -v systemctl >/dev/null 2>&1; then
        systemctl daemon-reload >/dev/null 2>&1 || true
    fi

    if [[ "${old_mode}" == "native" || -z "${old_mode}" ]]; then
        for svc in xrdp.service xrdp-sesman.service; do
            if unit_exists "${svc}"; then
                systemctl disable --now "${svc}" >/dev/null 2>&1 || true
            fi
        done
    fi

    # 3. Clean firewall rules created for the DVC-Fast port
    if [[ -n "${old_port}" ]]; then
        log_info "清理連接埠 ${old_port} 的主機防火牆規則..."
        cleanup_firewall_port "${old_port}"
    fi

    # 4. Remove DVC-Fast config, sysctl, polkit, and CLI files
    rm -f /etc/sysctl.d/99-dvc-fast.conf
    rm -f /etc/polkit-1/localauthority/50-local.d/45-dvc-allow-colord.pkla
    rm -f /etc/polkit-1/rules.d/45-dvc-allow-colord.rules
    rm -f "${DVC_CLI_LINK}"
    rm -rf "${DVC_CONFIG_DIR}"

    if [[ "${purge_data}" == "true" ]]; then
        rm -rf "${DVC_INSTALL_DIR:?}"
        log_ok "已完整移除 DVC-Fast 程式目錄與容器資料 (${DVC_INSTALL_DIR})。"
    else
        rm -rf "${DVC_INSTALL_DIR:?}/install.sh" \
               "${DVC_INSTALL_DIR:?}/bin" \
               "${DVC_INSTALL_DIR:?}/lib" \
               "${DVC_INSTALL_DIR:?}/docker" \
               "${DVC_INSTALL_DIR:?}/libexec" \
               "${DVC_INSTALL_DIR:?}/novnc-web" \
               "${DVC_DOCKER_DIR:?}"
        rmdir "${DVC_INSTALL_DIR}" 2>/dev/null || true
        if [[ -d "${DVC_DATA_DIR}" ]]; then
            log_info "已保留使用者家目錄資料於 ${DVC_DATA_DIR}（如需徹底刪除請手動移除）。"
        fi
    fi

    log_ok "DVC-Fast 卸載完成！（系統 Swap 與桌面帳號未自動刪除，以免影響既有資料）"
}
