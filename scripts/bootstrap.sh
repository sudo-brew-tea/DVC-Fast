#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Remote Bootstrap Installer (zero git dependency)
# Usage:
#   bash <(curl -fsSL https://raw.githubusercontent.com/sudo-brew-tea/DVC-Fast/main/scripts/bootstrap.sh)
#   bash <(curl -fsSL https://raw.githubusercontent.com/sudo-brew-tea/DVC-Fast/main/scripts/bootstrap.sh) v1.1.0
# ==============================================================================
set -euo pipefail

readonly REPO_SLUG="sudo-brew-tea/DVC-Fast"
readonly INSTALL_DIR="/opt/dvc-fast"
readonly CLI_LOWER="/usr/local/bin/dvc-fast"
readonly CLI_UPPER="/usr/local/bin/DVC-Fast"

if [[ "${EUID}" -ne 0 ]]; then
    echo "[ERR ] Please run as root or with sudo." >&2
    exit 1
fi

TARGET_REF="main"
FORWARD_ARGS=()

if [[ $# -gt 0 ]]; then
    if [[ "$1" != --* && "$1" != -* ]]; then
        TARGET_REF="$1"
        shift
    fi
    if [[ "${1:-}" == "--" ]]; then
        shift
    fi
    FORWARD_ARGS=("$@")
fi

if ! command -v tar >/dev/null 2>&1; then
    echo "[INFO] Installing tar..."
    apt-get update -y && apt-get install -y tar
fi

if [[ "${TARGET_REF}" == "main" || "${TARGET_REF}" == "master" ]]; then
    TARBALL_URL="https://github.com/${REPO_SLUG}/archive/refs/heads/${TARGET_REF}.tar.gz"
else
    TARBALL_URL="https://github.com/${REPO_SLUG}/archive/refs/tags/${TARGET_REF}.tar.gz"
fi

TMP_DIR="$(mktemp -d)"
cleanup() {
    rm -rf "${TMP_DIR:?}"
}
trap cleanup EXIT

echo "[INFO] Downloading DVC-Fast (${TARGET_REF}) from GitHub..."
if command -v curl >/dev/null 2>&1; then
    curl -fsSL --max-time 60 -o "${TMP_DIR}/dvc-fast.tar.gz" "${TARBALL_URL}"
elif command -v wget >/dev/null 2>&1; then
    wget -q --timeout=60 -O "${TMP_DIR}/dvc-fast.tar.gz" "${TARBALL_URL}"
else
    echo "[ERR ] Neither curl nor wget is installed. Please install curl first." >&2
    exit 1
fi

tar -xzf "${TMP_DIR}/dvc-fast.tar.gz" -C "${TMP_DIR}"

SRC_DIR=""
for d in "${TMP_DIR}"/*; do
    if [[ -d "${d}" && -f "${d}/install.sh" && -f "${d}/bin/dvc-fast" ]]; then
        SRC_DIR="${d}"
        break
    fi
done

if [[ -z "${SRC_DIR}" ]]; then
    echo "[ERR ] Failed to locate DVC-Fast source files in archive." >&2
    exit 1
fi

# Sync program files into /opt/dvc-fast without touching /etc/dvc-fast or /opt/dvc-fast/data
install -d -m 0755 "${INSTALL_DIR}"
rm -rf "${INSTALL_DIR:?}/lib" \
       "${INSTALL_DIR:?}/bin" \
       "${INSTALL_DIR:?}/docker" \
       "${INSTALL_DIR:?}/scripts"
cp -a "${SRC_DIR}/install.sh" "${INSTALL_DIR}/install.sh"
cp -a "${SRC_DIR}/lib" "${INSTALL_DIR}/lib"
cp -a "${SRC_DIR}/bin" "${INSTALL_DIR}/bin"
cp -a "${SRC_DIR}/docker" "${INSTALL_DIR}/docker"
if [[ -d "${SRC_DIR}/scripts" ]]; then
    cp -a "${SRC_DIR}/scripts" "${INSTALL_DIR}/scripts"
fi

chmod 755 "${INSTALL_DIR}/install.sh" \
          "${INSTALL_DIR}/bin/dvc-fast" \
          "${INSTALL_DIR}/docker/entrypoint.sh" \
          "${INSTALL_DIR}/docker/dvc-set-password.sh"

install -d -m 0755 /usr/local/bin
ln -sf "${INSTALL_DIR}/bin/dvc-fast" "${CLI_LOWER}"
ln -sf "${INSTALL_DIR}/bin/dvc-fast" "${CLI_UPPER}"

echo "[ OK ] DVC-Fast installed to ${INSTALL_DIR} (commands: DVC-Fast / dvc-fast)."

if (( ${#FORWARD_ARGS[@]} > 0 )); then
    exec bash "${INSTALL_DIR}/install.sh" "${FORWARD_ARGS[@]}"
elif [[ -t 0 ]]; then
    exec "${CLI_UPPER}"
elif [[ -r /dev/tty ]]; then
    # Reattach controlling terminal when invoked via `curl ... | sudo bash`
    exec "${CLI_UPPER}" </dev/tty
else
    echo "[INFO] Run 'sudo DVC-Fast' in an interactive SSH session to open the Control Panel."
fi
