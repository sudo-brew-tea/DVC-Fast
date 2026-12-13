#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: uninstall.sh
# Cleanly removes Native services, multi-instance Docker containers, Caddy
# snippets, firewall rules, symlinks, and metadata.
# ==============================================================================

if [[ -n "${_DVC_UNINSTALL_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_UNINSTALL_LOADED=1

# Stop host Native desktop services and remove native Caddy snippet
stop_native_host_services() {
    local svc
    for svc in dvc-novnc.service dvc-vnc.service xrdp.service xrdp-sesman.service; do
        if unit_exists "${svc}"; then
            systemctl disable --now "${svc}" >/dev/null 2>&1 || true
        fi
    done

    remove_caddy_site "native"

    if has_native_deployment; then
        local native_port=""
        native_port="$(
            load_config >/dev/null 2>&1 || exit 0
            printf "%s" "${PORT:-}"
        )"
        if [[ -n "${native_port}" ]]; then
            cleanup_firewall_port "${native_port}"
        fi
        rm -f "${DVC_CONFIG_FILE}"
    fi
}

# Stop and remove ALL DVC-Fast Docker containers (multi-instance + legacy v1.0.0)
stop_dvc_docker_container() {
    local remove_images="${1:-false}"

    if ! command -v docker >/dev/null 2>&1; then
        return 0
    fi

    local inst
    while IFS= read -r inst; do
        [[ -z "${inst}" ]] && continue
        local cfile cname iport
        cfile="$(
            load_instance_config "${inst}" >/dev/null 2>&1 || exit 0
            printf "%s" "${COMPOSE_FILE:-}"
        )"
        cname="$(
            load_instance_config "${inst}" >/dev/null 2>&1 || exit 0
            printf "%s" "${CONTAINER_NAME:-}"
        )"
        iport="$(
            load_instance_config "${inst}" >/dev/null 2>&1 || exit 0
            printf "%s" "${PORT:-}"
        )"

        log_info "Stopping Docker instance [${inst}] (${cname})..."
        if [[ -n "${cfile}" && -f "${cfile}" ]]; then
            if [[ "${remove_images}" == "true" ]]; then
                docker compose -f "${cfile}" down --rmi local >/dev/null 2>&1 || true
            else
                docker compose -f "${cfile}" down >/dev/null 2>&1 || true
            fi
        elif [[ -n "${cname}" ]]; then
            docker rm -f "${cname}" >/dev/null 2>&1 || true
        fi

        remove_caddy_site "${inst}"
        [[ -n "${iport}" ]] && cleanup_firewall_port "${iport}"
        rm -f "$(instance_config_path "${inst}")"
    done < <(list_docker_instances)

    # Also clean legacy v1.0.0 container if still present
    if [[ -f "${DVC_DOCKER_DIR}/docker-compose.yml" ]]; then
        if [[ "${remove_images}" == "true" ]]; then
            docker compose -f "${DVC_DOCKER_DIR}/docker-compose.yml" down --rmi local >/dev/null 2>&1 || true
        else
            docker compose -f "${DVC_DOCKER_DIR}/docker-compose.yml" down >/dev/null 2>&1 || true
        fi
    else
        local existing_containers
        existing_containers="$(docker ps -a --format '{{.Names}}' 2>/dev/null || true)"
        if grep -Fxq 'dvc-fast' <<< "${existing_containers}"; then
            docker rm -f dvc-fast >/dev/null 2>&1 || true
        fi
    fi
}

run_uninstall() {
    local purge_data="${1:-false}"

    log_step "Uninstalling DVC-Fast"

    # 1. Stop and remove all Docker instances (multi-instance + legacy)
    stop_dvc_docker_container "true"

    # 2. Stop and disable Native services and remove generated unit files
    stop_native_host_services
    rm -f /etc/systemd/system/dvc-novnc.service /etc/systemd/system/dvc-vnc.service
    if command -v systemctl >/dev/null 2>&1; then
        systemctl daemon-reload >/dev/null 2>&1 || true
    fi

    # 3. Remove Caddy snippets managed by DVC-Fast
    if [[ -d "${DVC_CADDY_SNIPPETS_DIR}" ]]; then
        rm -f "${DVC_CADDY_SNIPPETS_DIR:?}"/*.caddy
        if command -v caddy >/dev/null 2>&1 && systemctl is-active --quiet caddy 2>/dev/null; then
            if caddy validate --config /etc/caddy/Caddyfile >/dev/null 2>&1; then
                systemctl reload caddy >/dev/null 2>&1 || true
            fi
        fi
    fi

    # 4. Remove DVC-Fast config, sysctl, polkit, and CLI symlinks
    rm -f /etc/sysctl.d/99-dvc-fast.conf
    rm -f /etc/polkit-1/localauthority/50-local.d/45-dvc-allow-colord.pkla
    rm -f /etc/polkit-1/rules.d/45-dvc-allow-colord.rules
    rm -f "${DVC_CLI_LINK}" "${DVC_CLI_LINK_UPPER}"
    rm -rf "${DVC_CONFIG_DIR:?}"

    if [[ "${purge_data}" == "true" ]]; then
        rm -rf "${DVC_INSTALL_DIR:?}"
        log_ok "Completely removed DVC-Fast and all persisted data (${DVC_INSTALL_DIR})."
    else
        rm -rf "${DVC_INSTALL_DIR:?}/install.sh" \
               "${DVC_INSTALL_DIR:?}/bin" \
               "${DVC_INSTALL_DIR:?}/lib" \
               "${DVC_INSTALL_DIR:?}/docker" \
               "${DVC_INSTALL_DIR:?}/scripts" \
               "${DVC_INSTALL_DIR:?}/libexec" \
               "${DVC_INSTALL_DIR:?}/novnc-web" \
               "${DVC_DOCKER_DIR:?}" \
               "${DVC_DOCKER_INSTANCES_DIR:?}"
        rmdir "${DVC_INSTALL_DIR}" 2>/dev/null || true
        if [[ -d "${DVC_DATA_DIR}" ]]; then
            log_info "Preserved user data at ${DVC_DATA_DIR} (delete manually if no longer needed)."
        fi
    fi

    log_ok "DVC-Fast uninstalled cleanly (host Swap and Linux user accounts were kept intact)."
}
