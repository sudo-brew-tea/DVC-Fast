#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: instances.sh
# Manages Docker multi-instance metadata, legacy v1.0.0 migration, port
# conflict checks across all hosts, and automatic Native/Docker mode detection.
# ==============================================================================

if [[ -n "${_DVC_INSTANCES_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_INSTANCES_LOADED=1

validate_instance_name() {
    local name="${1:-}"
    if [[ -z "${name}" || "${name}" == "native" || "${name}" == "all" ]]; then
        return 1
    fi
    [[ "${name}" =~ ^[a-z0-9][a-z0-9_-]{0,23}$ ]]
}

instance_config_path() {
    local name="$1"
    printf "%s/%s.env" "${DVC_INSTANCES_DIR}" "${name}"
}

# Migrate legacy v1.0.0 single-container Docker config into instances/default.env
migrate_legacy_docker_if_needed() {
    if [[ ! -r "${DVC_CONFIG_FILE}" ]]; then
        return 0
    fi

    local legacy_mode=""
    legacy_mode="$(
        # shellcheck source=/dev/null
        source "${DVC_CONFIG_FILE}"
        printf "%s" "${DEPLOY_MODE:-}"
    )"

    if [[ "${legacy_mode}" != "docker" ]]; then
        return 0
    fi

    # Skip if multi-instance directory already contains entries
    if [[ -d "${DVC_INSTANCES_DIR}" ]]; then
        local existing_f
        for existing_f in "${DVC_INSTANCES_DIR}"/*.env; do
            if [[ -f "${existing_f}" ]]; then
                return 0
            fi
        done
    fi

    install -d -m 0750 "${DVC_INSTANCES_DIR}"
    local target="${DVC_INSTANCES_DIR}/default.env"
    cp -a "${DVC_CONFIG_FILE}" "${target}"
    cat >> "${target}" <<EOF
INSTANCE_NAME='default'
CONTAINER_NAME='dvc-fast'
COMPOSE_FILE='${DVC_DOCKER_DIR}/docker-compose.yml'
DATA_DIR='${DVC_DATA_DIR}'
EOF
    chmod 600 "${target}"
    rm -f "${DVC_CONFIG_FILE}"

    DVC_ACTIVE_MODE="docker"
    DVC_CURRENT_INSTANCE="default"
    save_global_config
}

# Output one Docker instance name per line (sorted)
list_docker_instances() {
    if [[ ! -d "${DVC_INSTANCES_DIR}" ]]; then
        return 0
    fi
    local f
    for f in "${DVC_INSTANCES_DIR}"/*.env; do
        [[ -f "${f}" ]] || continue
        basename "${f}" .env
    done
}

count_docker_instances() {
    local count=0
    local name
    while IFS= read -r name; do
        [[ -n "${name}" ]] && count=$((count + 1))
    done < <(list_docker_instances)
    printf "%d" "${count}"
}

instance_exists() {
    local name="$1"
    [[ -f "$(instance_config_path "${name}")" ]]
}

save_instance_config() {
    local name="$1"
    sync_web_tls_vars
    install -d -m 0750 "${DVC_INSTANCES_DIR}"
    local cfg_file tmp_cfg
    cfg_file="$(instance_config_path "${name}")"
    tmp_cfg="${cfg_file}.tmp"

    # shellcheck disable=SC2153
    cat > "${tmp_cfg}" <<EOF
# DVC-Fast Docker instance metadata (do NOT store plaintext passwords here)
DVC_VERSION='${DVC_VERSION}'
INSTANCE_NAME='${name}'
CONTAINER_NAME='${CONTAINER_NAME:-dvc-fast-${name}}'
COMPOSE_FILE='${COMPOSE_FILE:-${DVC_DOCKER_INSTANCES_DIR}/${name}/docker-compose.yml}'
DATA_DIR='${DATA_DIR:-${DVC_DATA_INSTANCES_DIR}/${name}}'
DEPLOY_MODE='docker'
DESKTOP_UI='${DESKTOP_UI}'
CONN_MODE='${CONN_MODE}'
BIND_ADDR='${BIND_ADDR}'
PORT='${PORT}'
VNC_INTERNAL_PORT='${VNC_INTERNAL_PORT:-5901}'
WEB_BACKEND_PORT='${WEB_BACKEND_PORT:-16080}'
RDP_USER='${RDP_USER}'
GRANT_SUDO='${GRANT_SUDO}'
SWAP_SIZE_GB='${SWAP_SIZE_GB}'
INSTALL_FIREFOX='${INSTALL_FIREFOX}'
ENABLE_DUMMY_AUDIO='${ENABLE_DUMMY_AUDIO}'
WEB_TLS='${WEB_TLS}'
WEB_TLS_MODE='${WEB_TLS_MODE:-none}'
WEB_DOMAIN='${WEB_DOMAIN:-}'
VNC_RESOLUTION='${VNC_RESOLUTION}'
HOST_OS_ID='${HOST_OS_ID}'
HOST_OS_VERSION='${HOST_OS_VERSION}'
DOCKER_BASE_IMAGE='${DOCKER_BASE_IMAGE:-}'
INSTALL_TIME='$(date -u +"%Y-%m-%dT%H:%M:%SZ")'
EOF
    chmod 600 "${tmp_cfg}"
    mv "${tmp_cfg}" "${cfg_file}"
}

load_instance_config() {
    local name="$1"
    local cfg_file
    cfg_file="$(instance_config_path "${name}")"
    if [[ ! -r "${cfg_file}" ]]; then
        return 1
    fi
    # Reset optional fields before sourcing
    CONTAINER_NAME=""
    COMPOSE_FILE=""
    DATA_DIR=""
    WEB_DOMAIN=""
    WEB_TLS_MODE=""
    WEB_BACKEND_PORT=""
    # shellcheck source=/dev/null
    source "${cfg_file}"
    INSTANCE_NAME="${INSTANCE_NAME:-${name}}"
    CONTAINER_NAME="${CONTAINER_NAME:-dvc-fast-${name}}"
    COMPOSE_FILE="${COMPOSE_FILE:-${DVC_DOCKER_INSTANCES_DIR}/${name}/docker-compose.yml}"
    DATA_DIR="${DATA_DIR:-${DVC_DATA_INSTANCES_DIR}/${name}}"
    sync_web_tls_vars
    return 0
}

# Check whether a Native deployment exists
has_native_deployment() {
    if [[ ! -r "${DVC_CONFIG_FILE}" ]]; then
        return 1
    fi
    local dm=""
    dm="$(
        # shellcheck source=/dev/null
        source "${DVC_CONFIG_FILE}"
        printf "%s" "${DEPLOY_MODE:-}"
    )"
    [[ "${dm}" == "native" ]]
}

# Auto-detect active runtime mode: "native", "docker", or "none"
detect_runtime_mode() {
    migrate_legacy_docker_if_needed
    load_global_config || true

    local has_native=false
    local docker_count=0
    has_native_deployment && has_native=true
    docker_count="$(count_docker_instances)"

    if (( docker_count > 0 )) && [[ "${has_native}" == "false" ]]; then
        DVC_ACTIVE_MODE="docker"
    elif [[ "${has_native}" == "true" ]] && (( docker_count == 0 )); then
        DVC_ACTIVE_MODE="native"
    elif (( docker_count > 0 )) && [[ "${has_native}" == "true" ]]; then
        # Preserve explicit preference if valid, otherwise default to docker
        if [[ "${DVC_ACTIVE_MODE:-}" != "native" && "${DVC_ACTIVE_MODE:-}" != "docker" ]]; then
            DVC_ACTIVE_MODE="docker"
        fi
    else
        DVC_ACTIVE_MODE="none"
        DVC_CURRENT_INSTANCE=""
    fi

    # Ensure DVC_CURRENT_INSTANCE points to an existing Docker instance when in docker mode
    if [[ "${DVC_ACTIVE_MODE}" == "docker" ]]; then
        if [[ -z "${DVC_CURRENT_INSTANCE:-}" ]] || ! instance_exists "${DVC_CURRENT_INSTANCE}"; then
            DVC_CURRENT_INSTANCE="$(list_docker_instances | head -n 1 || true)"
        fi
    fi

    printf "%s" "${DVC_ACTIVE_MODE}"
}

is_docker_instance_running() {
    local name="$1"
    command -v docker >/dev/null 2>&1 || return 1
    local cname=""
    cname="$(
        load_instance_config "${name}" >/dev/null 2>&1 || exit 1
        printf "%s" "${CONTAINER_NAME}"
    )" || return 1
    local state
    state="$(docker inspect -f '{{.State.Running}}' "${cname}" 2>/dev/null || echo false)"
    [[ "${state}" == "true" ]]
}

count_running_docker_instances() {
    local running=0
    local name
    while IFS= read -r name; do
        [[ -z "${name}" ]] && continue
        if is_docker_instance_running "${name}"; then
            running=$((running + 1))
        fi
    done < <(list_docker_instances)
    printf "%d" "${running}"
}

is_native_service_running() {
    has_native_deployment || return 1
    local cm="" tls_m=""
    cm="$(
        load_config >/dev/null 2>&1 || exit 1
        printf "%s" "${CONN_MODE:-}"
    )" || return 1
    tls_m="$(
        load_config >/dev/null 2>&1 || exit 1
        printf "%s" "${WEB_TLS_MODE:-none}"
    )" || return 1

    case "${cm}" in
        xrdp)
            systemctl is-active --quiet xrdp && systemctl is-active --quiet xrdp-sesman
            ;;
        vnc)
            systemctl is-active --quiet dvc-vnc.service
            ;;
        web)
            if ! systemctl is-active --quiet dvc-vnc.service || ! systemctl is-active --quiet dvc-novnc.service; then
                return 1
            fi
            if [[ "${tls_m}" == "domain" || "${tls_m}" == "ip-cert" ]]; then
                systemctl is-active --quiet caddy
            fi
            ;;
        *)
            return 1
            ;;
    esac
}

# Check if a port is allocated by ANY other DVC-Fast instance or live socket
is_port_allocated_anywhere() {
    local check_port="$1"
    local exclude_instance="${2:-}"

    if is_port_in_use "${check_port}"; then
        return 0
    fi

    local name p
    local -a used_arr
    while IFS= read -r name; do
        [[ -z "${name}" || "${name}" == "${exclude_instance}" ]] && continue
        local used_ports
        used_ports="$(
            load_instance_config "${name}" >/dev/null 2>&1 || exit 0
            printf "%s %s %s" "${PORT:-}" "${WEB_BACKEND_PORT:-}" "${VNC_INTERNAL_PORT:-}"
        )"
        read -r -a used_arr <<< "${used_ports}"
        for p in "${used_arr[@]}"; do
            if [[ "${p}" == "${check_port}" ]]; then
                return 0
            fi
        done
    done < <(list_docker_instances)

    if [[ "${exclude_instance}" != "native" ]] && has_native_deployment; then
        local native_ports
        native_ports="$(
            load_config >/dev/null 2>&1 || exit 0
            printf "%s %s %s" "${PORT:-}" "${WEB_BACKEND_PORT:-}" "${VNC_INTERNAL_PORT:-}"
        )"
        read -r -a used_arr <<< "${native_ports}"
        for p in "${used_arr[@]}"; do
            if [[ "${p}" == "${check_port}" ]]; then
                return 0
            fi
        done
    fi

    return 1
}

suggest_free_port() {
    local conn_mode="$1"
    local tls_mode="${2:-none}"
    local exclude_instance="${3:-}"
    local p

    if [[ "${conn_mode}" == "web" && ( "${tls_mode}" == "domain" || "${tls_mode}" == "ip-cert" ) ]]; then
        if ! is_port_allocated_anywhere "443" "${exclude_instance}"; then
            printf "443"
            return 0
        fi
        for (( p = 6443; p <= 6599; p++ )); do
            if ! is_port_allocated_anywhere "${p}" "${exclude_instance}"; then
                printf "%s" "${p}"
                return 0
            fi
        done
    fi

    local base
    base="$(default_port_for_conn "${conn_mode}")"
    for (( p = base; p <= base + 200; p++ )); do
        if ! is_port_allocated_anywhere "${p}" "${exclude_instance}"; then
            printf "%s" "${p}"
            return 0
        fi
    done

    printf "%s" "${base}"
}

suggest_next_instance_name() {
    local idx=1
    while instance_exists "dvc-${idx}"; do
        idx=$((idx + 1))
    done
    printf "dvc-%d" "${idx}"
}

# Allocate a loopback backend port that does not collide with any existing instance
allocate_unique_backend_port() {
    local preferred="${1:-16080}"
    local exclude_instance="${2:-}"

    if [[ -n "${preferred}" ]] && ! is_port_allocated_anywhere "${preferred}" "${exclude_instance}"; then
        printf "%s" "${preferred}"
        return 0
    fi

    local p
    for (( p = 16080; p <= 16999; p++ )); do
        if ! is_port_allocated_anywhere "${p}" "${exclude_instance}"; then
            printf "%s" "${p}"
            return 0
        fi
    done

    die "No available loopback backend port in 16080-16999."
}
