#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: docker_mode.sh
# Manages Docker Engine installation, docker-compose.yml generation, image
# building, readiness synchronization, and secret-free password injection.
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
    log_step "檢查並配置 Docker Engine 與 Docker Compose"

    if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
        systemctl enable --now docker >/dev/null 2>&1 || true
        log_ok "已偵測到 Docker 與 Docker Compose 插件。"
        return 0
    fi

    log_info "正在從 Docker 官方套件庫安裝 Docker Engine（${HOST_OS_ID} ${HOST_OS_CODENAME}）..."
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
    log_ok "Docker Engine 與 Docker Compose 安裝完成。"
}

container_internal_port() {
    case "${1:-xrdp}" in
        xrdp) echo "3389" ;;
        vnc)  echo "5901" ;;
        web)  echo "6080" ;;
        *)    die "未知的連線模式：${1:-}" ;;
    esac
}

generate_docker_compose() {
    local base_image="$1"
    local internal_port
    internal_port="$(container_internal_port "${CONN_MODE}")"

    install -d -m 0755 "${DVC_DOCKER_DIR}" "${DVC_DATA_DIR}/home" "${DVC_DATA_DIR}/state"

    local cert_mount=""
    if [[ "${CONN_MODE}" == "web" && "${WEB_TLS}" == "true" ]]; then
        cert_mount="      - ${DVC_CERT_DIR}:/etc/dvc-fast/certs:ro"
    fi

    cat > "${DVC_DOCKER_DIR}/docker-compose.yml" <<EOF
services:
  dvc-fast:
    container_name: dvc-fast
    image: dvc-fast:${DESKTOP_UI}-${CONN_MODE}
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
      DVC_WEB_TLS: "${WEB_TLS}"
      DVC_INSTALL_FIREFOX: "${INSTALL_FIREFOX}"
      DVC_ENABLE_DUMMY_AUDIO: "${ENABLE_DUMMY_AUDIO}"
    ports:
      - "${BIND_ADDR}:${PORT}:${internal_port}"
    volumes:
      - ${DVC_DATA_DIR}/home:/home/${RDP_USER}
      - ${DVC_DATA_DIR}/state:/var/lib/dvc-fast
${cert_mount}
EOF
}

wait_for_container_init() {
    local tries=0
    local max_tries=30

    while (( tries < max_tries )); do
        local running_state
        running_state="$(docker inspect -f '{{.State.Running}}' dvc-fast 2>/dev/null || echo false)"
        if [[ "${running_state}" == "true" ]]; then
            if docker exec dvc-fast test -f /run/dvc-init-done >/dev/null 2>&1; then
                return 0
            fi
        fi
        tries=$((tries + 1))
        sleep 1
    done

    die "等待 Docker 容器初始化完成 (/run/dvc-init-done) 逾時，請執行 docker logs dvc-fast 排查原因。"
}

deploy_docker_mode() {
    ensure_docker_installed

    # Stop any previous Native DVC-Fast host services to avoid port conflicts
    local native_unit
    for native_unit in dvc-novnc.service dvc-vnc.service xrdp.service xrdp-sesman.service; do
        if unit_exists "${native_unit}"; then
            systemctl disable --now "${native_unit}" >/dev/null 2>&1 || true
        fi
    done

    if [[ "${CONN_MODE}" == "web" && "${WEB_TLS}" == "true" ]]; then
        apt_update_once
        apt-get install "${APT_OPTS[@]}" openssl
        generate_web_tls_cert "${DVC_CERT_DIR}"
    fi

    DOCKER_BASE_IMAGE="$(resolve_docker_base_image)"
    log_step "建置並啟動 Docker 容器（基底：${DOCKER_BASE_IMAGE}，UI：${DESKTOP_UI}，協定：${CONN_MODE}）"

    generate_docker_compose "${DOCKER_BASE_IMAGE}"

    docker compose -f "${DVC_DOCKER_DIR}/docker-compose.yml" build
    docker compose -f "${DVC_DOCKER_DIR}/docker-compose.yml" up -d --force-recreate

    # Wait until container entrypoint finishes initialization to avoid password race
    wait_for_container_init

    # Inject password securely via stdin (zero plaintext secrets in compose/env/inspect)
    printf '%s:%s\n' "${RDP_USER}" "${RDP_PASS}" \
        | docker exec -i dvc-fast /usr/local/bin/dvc-set-password.sh

    log_ok "Docker 容器 dvc-fast 已啟動並完成安全憑證寫入。"
}
