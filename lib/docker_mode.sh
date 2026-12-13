#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: docker_mode.sh
# Manages Docker Engine installation, multi-instance docker-compose.yml
# generation, Caddy HTTPS integration, readiness sync, and stdin password setup.
# ==============================================================================

if [[ -n "${_DVC_DOCKER_MODE_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_DOCKER_MODE_LOADED=1

resolve_docker_base_image() {
    if [[ -n "${DOCKER_BASE_IMAGE:-}" ]]; then
        printf "%s" "${DOCKER_BASE_IMAGE}"
        return 0
    fi

    case "${HOST_OS_ID}" in
        ubuntu)
            case "${HOST_OS_VERSION}" in
                22.04|24.04) printf "ubuntu:%s" "${HOST_OS_VERSION}" ;;
                *) printf "ubuntu:22.04" ;;
            esac
            ;;
        debian)
            case "${HOST_OS_VERSION}" in
                11|12|13) printf "debian:%s-slim" "${HOST_OS_VERSION}" ;;
                *) printf "debian:12-slim" ;;
            esac
            ;;
        *)
            printf "ubuntu:22.04"
            ;;
    esac
}

ensure_docker_installed() {
    log_step "Checking / Installing Docker Engine & Docker Compose"

    if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
        systemctl enable --now docker >/dev/null 2>&1 || true
        log_ok "Docker and Docker Compose plugin detected."
        return 0
    fi

    log_info "Installing Docker Engine from official APT repository (${HOST_OS_ID} ${HOST_OS_CODENAME})..."
    apt_update_once
    apt-get install "${APT_OPTS[@]}" ca-certificates curl gnupg

    install -d -m 0755 /etc/apt/keyrings
    local docker_distro="${HOST_OS_ID}"
    [[ "${docker_distro}" != "ubuntu" && "${docker_distro}" != "debian" ]] && docker_distro="ubuntu"

    curl -fsSL "https://download.docker.com/linux/${docker_distro}/gpg" \
        -o /etc/apt/keyrings/docker.asc
    chmod a+r /etc/apt/keyrings/docker.asc

    printf 'deb [arch=%s signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/%s %s stable\n' \
        "${HOST_ARCH}" "${docker_distro}" "${HOST_OS_CODENAME}" \
        > /etc/apt/sources.list.d/docker.list

    apt_update_once true
    apt-get install "${APT_OPTS[@]}" docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

    systemctl enable --now docker
    log_ok "Docker Engine and Docker Compose installed."
}

container_internal_port() {
    case "${1:-xrdp}" in
        xrdp) echo "3389" ;;
        vnc)  echo "5901" ;;
        web)  echo "6080" ;;
        *)    die "Unknown connection mode: ${1:-}" ;;
    esac
}

generate_docker_compose() {
    local base_image="$1"
    local inst_name="${INSTANCE_NAME:-dvc-1}"
    local cname="${CONTAINER_NAME:-dvc-fast-${inst_name}}"
    local compose_file="${COMPOSE_FILE:-${DVC_DOCKER_INSTANCES_DIR}/${inst_name}/docker-compose.yml}"
    local data_dir="${DATA_DIR:-${DVC_DATA_INSTANCES_DIR}/${inst_name}}"
    local compose_dir
    compose_dir="$(dirname "${compose_file}")"

    local internal_port
    internal_port="$(container_internal_port "${CONN_MODE}")"

    install -d -m 0755 "${compose_dir}" "${data_dir}/home" "${data_dir}/state"

    local container_web_tls="false"
    local host_port_mapping="${BIND_ADDR}:${PORT}:${internal_port}"
    local cert_mount=""

    if [[ "${CONN_MODE}" == "web" ]]; then
        case "${WEB_TLS_MODE:-none}" in
            domain|ip-cert)
                # Caddy handles TLS publicly and proxies to loopback backend port
                container_web_tls="false"
                host_port_mapping="127.0.0.1:${WEB_BACKEND_PORT}:${internal_port}"
                ;;
            selfsigned)
                container_web_tls="true"
                cert_mount="      - ${DVC_CERT_DIR}/${inst_name}:/etc/dvc-fast/certs:ro"
                ;;
            none|*)
                container_web_tls="false"
                ;;
        esac
    fi

    cat > "${compose_file}" <<EOF
services:
  dvc-fast:
    container_name: ${cname}
    image: dvc-fast:${DESKTOP_UI}-${CONN_MODE}-${RDP_USER}
    build:
      context: ${DVC_INSTALL_DIR}
      dockerfile: docker/Dockerfile
      args:
        BASE_IMAGE: "${base_image}"
        DESKTOP_UI: "${DESKTOP_UI}"
        CONN_MODE: "${CONN_MODE}"
        INSTALL_FIREFOX: "${INSTALL_FIREFOX}"
        ENABLE_DUMMY_AUDIO: "${ENABLE_DUMMY_AUDIO}"
        RDP_USER: "${RDP_USER}"
        GRANT_SUDO: "${GRANT_SUDO}"
    restart: unless-stopped
    init: true
    shm_size: "1gb"
    environment:
      DVC_USER: "${RDP_USER}"
      DVC_DESKTOP_UI: "${DESKTOP_UI}"
      DVC_CONN_MODE: "${CONN_MODE}"
      DVC_VNC_RES: "${VNC_RESOLUTION}"
      DVC_WEB_TLS: "${container_web_tls}"
      DVC_INSTALL_FIREFOX: "${INSTALL_FIREFOX}"
      DVC_ENABLE_DUMMY_AUDIO: "${ENABLE_DUMMY_AUDIO}"
    ports:
      - "${host_port_mapping}"
    volumes:
      - ${data_dir}/home:/home/${RDP_USER}
      - ${data_dir}/state:/var/lib/dvc-fast
${cert_mount}
EOF
}

wait_for_container_init() {
    local cname="${1:-${CONTAINER_NAME:-dvc-fast}}"
    local tries=0
    local max_tries=30

    while (( tries < max_tries )); do
        local running_state
        running_state="$(docker inspect -f '{{.State.Running}}' "${cname}" 2>/dev/null || echo false)"
        if [[ "${running_state}" == "true" ]]; then
            if docker exec "${cname}" test -f /run/dvc-init-done >/dev/null 2>&1; then
                return 0
            fi
        fi
        tries=$((tries + 1))
        sleep 1
    done

    die "Timed out waiting for container ${cname} initialization (/run/dvc-init-done). Check: docker logs ${cname}"
}

deploy_docker_mode() {
    ensure_docker_installed

    local inst_name="${INSTANCE_NAME:-dvc-1}"
    CONTAINER_NAME="${CONTAINER_NAME:-dvc-fast-${inst_name}}"
    COMPOSE_FILE="${COMPOSE_FILE:-${DVC_DOCKER_INSTANCES_DIR}/${inst_name}/docker-compose.yml}"
    DATA_DIR="${DATA_DIR:-${DVC_DATA_INSTANCES_DIR}/${inst_name}}"

    # Stop any host Native services so Docker mode owns host ports cleanly
    if has_native_deployment; then
        stop_native_host_services
    fi

    if [[ "${CONN_MODE}" == "web" ]]; then
        case "${WEB_TLS_MODE:-none}" in
            selfsigned)
                remove_caddy_site "${inst_name}"
                apt_update_once
                apt-get install "${APT_OPTS[@]}" openssl
                generate_web_tls_cert "${DVC_CERT_DIR}/${inst_name}"
                ;;
            domain|ip-cert)
                WEB_BACKEND_PORT="$(allocate_unique_backend_port "${WEB_BACKEND_PORT:-16080}" "${inst_name}")"
                ;;
            none|*)
                remove_caddy_site "${inst_name}"
                ;;
        esac
    else
        remove_caddy_site "${inst_name}"
    fi

    DOCKER_BASE_IMAGE="$(resolve_docker_base_image)"
    log_step "Building & Starting Docker Instance [${inst_name}] (base: ${DOCKER_BASE_IMAGE}, UI: ${DESKTOP_UI}, conn: ${CONN_MODE})"

    generate_docker_compose "${DOCKER_BASE_IMAGE}"

    docker compose -f "${COMPOSE_FILE}" build
    docker compose -f "${COMPOSE_FILE}" up -d --force-recreate

    # Wait until container entrypoint finishes initialization to avoid password race
    wait_for_container_init "${CONTAINER_NAME}"

    # Inject password securely via stdin (zero plaintext secrets in compose/env/inspect)
    printf '%s:%s\n' "${RDP_USER}" "${RDP_PASS}" \
        | docker exec -i "${CONTAINER_NAME}" /usr/local/bin/dvc-set-password.sh

    # Configure Caddy reverse proxy after container backend is listening
    if [[ "${CONN_MODE}" == "web" && ( "${WEB_TLS_MODE}" == "domain" || "${WEB_TLS_MODE}" == "ip-cert" ) ]]; then
        setup_caddy_site "${inst_name}" "${WEB_TLS_MODE}" "${WEB_DOMAIN}" "${PORT}" "${WEB_BACKEND_PORT}"
    fi

    log_ok "Docker instance [${inst_name}] (${CONTAINER_NAME}) is running and credentials are configured."
}

delete_docker_instance() {
    local inst_name="$1"
    local purge_data="${2:-false}"

    if ! load_instance_config "${inst_name}"; then
        log_warn "Instance [${inst_name}] config not found."
        return 1
    fi

    log_step "Removing Docker Instance [${inst_name}] (${CONTAINER_NAME})"

    if command -v docker >/dev/null 2>&1; then
        if [[ -f "${COMPOSE_FILE}" ]]; then
            docker compose -f "${COMPOSE_FILE}" down >/dev/null 2>&1 || true
        else
            docker rm -f "${CONTAINER_NAME}" >/dev/null 2>&1 || true
        fi
    fi

    remove_caddy_site "${inst_name}"

    rm -f "$(instance_config_path "${inst_name}")"
    rm -rf "${DVC_CERT_DIR:?}/${inst_name}"

    if [[ -n "${PORT:-}" ]]; then
        cleanup_firewall_port_if_unused "${PORT}" "${inst_name}"
    fi

    local compose_dir
    compose_dir="$(dirname "${COMPOSE_FILE}")"
    if [[ "${compose_dir}" == "${DVC_DOCKER_INSTANCES_DIR}/"* ]]; then
        rm -rf "${compose_dir:?}"
    fi

    if [[ "${purge_data}" == "true" && -n "${DATA_DIR:-}" ]]; then
        if [[ "${DATA_DIR}" == "${DVC_DATA_INSTANCES_DIR}/"* ]]; then
            rm -rf "${DATA_DIR:?}"
            log_ok "Deleted instance [${inst_name}] and purged persisted data (${DATA_DIR})."
        elif [[ "${DATA_DIR}" == "${DVC_DATA_DIR}" ]]; then
            # Legacy v1.0.0 migrated instance: only remove legacy home/state, never instances/
            rm -rf "${DVC_DATA_DIR:?}/home" "${DVC_DATA_DIR:?}/state"
            log_ok "Deleted legacy instance [${inst_name}] and purged its home/state data."
        fi
    else
        log_ok "Deleted instance [${inst_name}] (home data preserved at ${DATA_DIR})."
    fi

    # Update global active instance pointer
    detect_runtime_mode >/dev/null
    save_global_config
}
