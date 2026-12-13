#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: updater.sh
# Checks latest GitHub release and updates /opt/dvc-fast via tarball (no git
# required) without modifying user configs or persisted data.
# ==============================================================================

if [[ -n "${_DVC_UPDATER_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_UPDATER_LOADED=1

http_fetch_text() {
    local url="$1"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --max-time 15 "${url}" 2>/dev/null
    elif command -v wget >/dev/null 2>&1; then
        wget -qO- --timeout=15 "${url}" 2>/dev/null
    else
        return 1
    fi
}

http_download_file() {
    local url="$1"
    local dest="$2"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --max-time 60 -o "${dest}" "${url}"
    elif command -v wget >/dev/null 2>&1; then
        wget -q --timeout=60 -O "${dest}" "${url}"
    else
        die "Neither curl nor wget is installed."
    fi
}

fetch_latest_github_tag() {
    local api_json=""
    api_json="$(http_fetch_text "https://api.github.com/repos/${DVC_REPO_SLUG}/releases/latest" || true)"
    if [[ -z "${api_json}" ]]; then
        return 1
    fi
    local tag
    tag="$(awk -F'"' '/"tag_name"/ {print $4; exit}' <<< "${api_json}")"
    if [[ -n "${tag}" ]]; then
        printf "%s" "${tag}"
        return 0
    fi
    return 1
}

run_self_update() {
    require_root
    local target_ref="${1:-}"

    log_step "Checking for DVC-Fast Updates (Current: v${DVC_VERSION})"

    if [[ -z "${target_ref}" ]]; then
        local latest_tag=""
        if latest_tag="$(fetch_latest_github_tag)"; then
            log_info "Latest GitHub Release: ${latest_tag} (Installed: v${DVC_VERSION})"
            if [[ "${latest_tag}" == "v${DVC_VERSION}" || "${latest_tag}" == "${DVC_VERSION}" ]]; then
                log_ok "You are already on the latest release (${latest_tag})."
                if [[ -t 0 ]] && prompt_yes_no "Force re-sync from latest main branch anyway?" "n"; then
                    target_ref="main"
                else
                    return 0
                fi
            else
                target_ref="${latest_tag}"
            fi
        else
            log_warn "Could not query latest release tag; falling back to 'main' branch."
            target_ref="main"
        fi
    fi

    local tarball_url=""
    if [[ "${target_ref}" == "main" || "${target_ref}" == "master" ]]; then
        tarball_url="https://github.com/${DVC_REPO_SLUG}/archive/refs/heads/${target_ref}.tar.gz"
    else
        tarball_url="https://github.com/${DVC_REPO_SLUG}/archive/refs/tags/${target_ref}.tar.gz"
    fi

    local tmp_dir
    tmp_dir="$(mktemp -d)"

    log_info "Downloading DVC-Fast (${target_ref})..."
    if ! http_download_file "${tarball_url}" "${tmp_dir}/dvc-fast.tar.gz"; then
        rm -rf "${tmp_dir:?}"
        die "Download failed: ${tarball_url}"
    fi

    if ! tar -xzf "${tmp_dir}/dvc-fast.tar.gz" -C "${tmp_dir}"; then
        rm -rf "${tmp_dir:?}"
        die "Failed to extract downloaded archive."
    fi

    local src_dir=""
    local d
    for d in "${tmp_dir}"/*; do
        if [[ -d "${d}" && -f "${d}/install.sh" && -f "${d}/bin/dvc-fast" ]]; then
            src_dir="${d}"
            break
        fi
    done

    if [[ -z "${src_dir}" ]]; then
        rm -rf "${tmp_dir:?}"
        die "Extracted archive does not contain a valid DVC-Fast repository layout."
    fi

    # Atomically refresh program files while keeping /etc/dvc-fast and /opt/dvc-fast/data intact
    install -d -m 0755 "${DVC_INSTALL_DIR}"
    rm -rf "${DVC_INSTALL_DIR:?}/lib" \
           "${DVC_INSTALL_DIR:?}/bin" \
           "${DVC_INSTALL_DIR:?}/docker" \
           "${DVC_INSTALL_DIR:?}/scripts"
    cp -a "${src_dir}/install.sh" "${DVC_INSTALL_DIR}/install.sh"
    cp -a "${src_dir}/lib" "${DVC_INSTALL_DIR}/lib"
    cp -a "${src_dir}/bin" "${DVC_INSTALL_DIR}/bin"
    cp -a "${src_dir}/docker" "${DVC_INSTALL_DIR}/docker"
    if [[ -d "${src_dir}/scripts" ]]; then
        cp -a "${src_dir}/scripts" "${DVC_INSTALL_DIR}/scripts"
    fi

    chmod 755 "${DVC_INSTALL_DIR}/install.sh" \
              "${DVC_INSTALL_DIR}/bin/dvc-fast" \
              "${DVC_INSTALL_DIR}/docker/entrypoint.sh" \
              "${DVC_INSTALL_DIR}/docker/dvc-set-password.sh"

    install -d -m 0755 /usr/local/bin
    ln -sf "${DVC_INSTALL_DIR}/bin/dvc-fast" "${DVC_CLI_LINK}"
    ln -sf "${DVC_INSTALL_DIR}/bin/dvc-fast" "${DVC_CLI_LINK_UPPER}"

    rm -rf "${tmp_dir:?}"
    log_ok "DVC-Fast updated successfully to ${target_ref}! Run 'sudo DVC-Fast' to launch."
}
