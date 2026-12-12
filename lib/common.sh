#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Core Library: common.sh
# Shared constants, logging, OS detection, validation, and config persistence.
# ==============================================================================

# Guard against double-sourcing
if [[ -n "${_DVC_COMMON_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_COMMON_LOADED=1

readonly DVC_VERSION="1.0.0"
readonly DVC_INSTALL_DIR="/opt/dvc-fast"
readonly DVC_CONFIG_DIR="/etc/dvc-fast"
readonly DVC_CONFIG_FILE="/etc/dvc-fast/config.env"
readonly DVC_CERT_DIR="/etc/dvc-fast/certs"
readonly DVC_CLI_LINK="/usr/local/bin/dvc-fast"
readonly DVC_DOCKER_DIR="/opt/dvc-fast/docker-runtime"
readonly DVC_DATA_DIR="/opt/dvc-fast/data"

# ANSI colors (automatically disabled when stdout is not a TTY)
if [[ -t 1 ]]; then
    readonly C_RED="\033[0;31m"
    readonly C_GREEN="\033[0;32m"
    readonly C_YELLOW="\033[1;33m"
    readonly C_BLUE="\033[0;34m"
    readonly C_CYAN="\033[0;36m"
    readonly C_BOLD="\033[1m"
    readonly C_DIM="\033[2m"
    readonly C_NC="\033[0m"
else
    readonly C_RED=""
    readonly C_GREEN=""
    readonly C_YELLOW=""
    readonly C_BLUE=""
    readonly C_CYAN=""
    readonly C_BOLD=""
    readonly C_DIM=""
    readonly C_NC=""
fi

# Non-interactive APT environment (avoids debconf and Ubuntu needrestart prompts)
export DEBIAN_FRONTEND="noninteractive"
export NEEDRESTART_MODE="l"
export NEEDRESTART_SUSPEND="1"
readonly APT_OPTS=(
    -y
    -o Dpkg::Options::="--force-confdef"
    -o Dpkg::Options::="--force-confold"
)

# ------------------------------------------------------------------------------
# Logging Helpers
# ------------------------------------------------------------------------------
log_info() {
    printf "%b[INFO]%b %s\n" "${C_BLUE}" "${C_NC}" "$*"
}

log_ok() {
    printf "%b[ OK ]%b %s\n" "${C_GREEN}" "${C_NC}" "$*"
}

log_warn() {
    printf "%b[WARN]%b %s\n" "${C_YELLOW}" "${C_NC}" "$*" >&2
}

log_err() {
    printf "%b[ERR ]%b %s\n" "${C_RED}" "${C_NC}" "$*" >&2
}

log_step() {
    printf "\n%b>>> %s%b\n" "${C_YELLOW}${C_BOLD}" "$*" "${C_NC}"
}

die() {
    log_err "$*"
    exit 1
}

# ------------------------------------------------------------------------------
# System & Safety Helpers
# ------------------------------------------------------------------------------
require_root() {
    if [[ "${EUID}" -ne 0 ]]; then
        die "請使用 root 權限或加上 sudo 執行此腳本（例如：sudo bash install.sh）"
    fi
}

# Pipe-free systemd unit check (avoids SIGPIPE / exit 141 under set -o pipefail)
unit_exists() {
    local unit="$1"
    command -v systemctl >/dev/null 2>&1 || return 1
    systemctl cat "${unit}" >/dev/null 2>&1
}

# Run apt-get update at most once per invocation unless forced
_DVC_APT_UPDATED=0
apt_update_once() {
    local force="${1:-false}"
    if [[ "${_DVC_APT_UPDATED}" -eq 0 ]] || [[ "${force}" == "true" ]]; then
        log_info "正在更新 APT 套件索引..."
        apt-get update -y
        _DVC_APT_UPDATED=1
    fi
}

# Detect host OS (environment-tested on Ubuntu; allows APT/Debian-family systems with a notice)
HOST_OS_ID=""
HOST_OS_VERSION=""
HOST_OS_CODENAME=""
HOST_OS_PRETTY=""
HOST_ARCH=""

detect_os() {
    local force_os="${1:-false}"

    if [[ ! -r /etc/os-release ]]; then
        die "無法讀取 /etc/os-release，不支援此作業系統。"
    fi

    # shellcheck source=/dev/null
    source /etc/os-release

    HOST_OS_ID="${ID:-unknown}"
    HOST_OS_VERSION="${VERSION_ID:-unknown}"
    HOST_OS_CODENAME="${VERSION_CODENAME:-unknown}"
    HOST_OS_PRETTY="${PRETTY_NAME:-${HOST_OS_ID} ${HOST_OS_VERSION}}"
    HOST_ARCH="$(dpkg --print-architecture 2>/dev/null || uname -m)"

    local id_like="${ID_LIKE:-}"
    local is_apt_family=false
    if [[ "${HOST_OS_ID}" == "ubuntu" || "${HOST_OS_ID}" == "debian" ]] \
        || [[ "${id_like}" == *"ubuntu"* || "${id_like}" == *"debian"* ]]; then
        if command -v apt-get >/dev/null 2>&1; then
            is_apt_family=true
        fi
    fi

    if [[ "${is_apt_family}" != "true" ]]; then
        if [[ "${force_os}" == "true" ]]; then
            log_warn "偵測到非 APT/Debian 系列系統：${HOST_OS_PRETTY}，因啟用 --force-os 將繼續執行。"
        else
            die "本工具僅適用於 APT 系列系統（偵測到：${HOST_OS_PRETTY}）。如欲強制執行請加上 --force-os。"
        fi
    elif [[ "${HOST_OS_ID}" != "ubuntu" ]]; then
        log_warn "偵測到 ${HOST_OS_PRETTY}：我們在環境測試時，僅做了 Ubuntu 的測試；若是其他作業系統，請自行確認是否能夠正常運行。"
    fi
}

get_total_ram_mb() {
    awk '/^MemTotal:/ {printf "%d", $2/1024}' /proc/meminfo 2>/dev/null || echo "0"
}

get_total_swap_mb() {
    awk '/^SwapTotal:/ {printf "%d", $2/1024}' /proc/meminfo 2>/dev/null || echo "0"
}

get_recommended_swap_gb() {
    local ram_mb
    ram_mb="$(get_total_ram_mb)"
    if (( ram_mb <= 2500 )); then
        echo "4"
    elif (( ram_mb <= 4500 )); then
        echo "2"
    else
        echo "0"
    fi
}

get_public_ip() {
    local ip=""
    if command -v curl >/dev/null 2>&1; then
        ip="$(curl -s4 --max-time 5 https://ifconfig.me 2>/dev/null || true)"
    elif command -v wget >/dev/null 2>&1; then
        ip="$(wget -qO- -4 --timeout=5 https://ifconfig.me 2>/dev/null || true)"
    fi

    # Validate IPv4 format
    if [[ ! "${ip}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
        ip="$(hostname -I 2>/dev/null | awk '{print $1}' || true)"
    fi
    if [[ -z "${ip}" ]]; then
        ip="<YOUR_VPS_IP>"
    fi
    printf "%s" "${ip}"
}

generate_random_password() {
    local length="${1:-14}"
    local charset="ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789"
    local pass=""
    if [[ -r /dev/urandom ]]; then
        pass="$(LC_ALL=C tr -dc "${charset}" </dev/urandom | head -c "${length}" || true)"
    fi
    if [[ "${#pass}" -lt "${length}" ]]; then
        pass="$(openssl rand -base64 24 2>/dev/null | tr -dc "${charset}" | head -c "${length}" || true)"
    fi
    if [[ "${#pass}" -lt 8 ]]; then
        die "無法產生隨機密碼，請手動指定密碼。"
    fi
    printf "%s" "${pass}"
}

# ------------------------------------------------------------------------------
# Validation & Port Helpers
# ------------------------------------------------------------------------------
validate_deploy_mode() {
    case "${1:-}" in
        native|docker) return 0 ;;
        *) return 1 ;;
    esac
}

validate_desktop_ui() {
    case "${1:-}" in
        openbox|lxde|xfce4) return 0 ;;
        *) return 1 ;;
    esac
}

validate_conn_mode() {
    case "${1:-}" in
        xrdp|vnc|web) return 0 ;;
        *) return 1 ;;
    esac
}

validate_bind_addr() {
    case "${1:-}" in
        0.0.0.0|127.0.0.1) return 0 ;;
        *)
            if [[ "${1:-}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
                return 0
            fi
            return 1
            ;;
    esac
}

validate_port() {
    local port="${1:-}"
    if [[ ! "${port}" =~ ^[0-9]+$ ]]; then
        return 1
    fi
    if (( port < 1024 || port > 65535 )); then
        return 1
    fi
    return 0
}

is_port_in_use() {
    local port="$1"
    local ss_out=""
    if command -v ss >/dev/null 2>&1; then
        ss_out="$(ss -H -ltn 2>/dev/null || true)"
        if awk -v p=":${port}$" '$4 ~ p {found=1; exit} END {exit !found}' <<< "${ss_out}"; then
            return 0
        fi
    fi
    return 1
}

# Choose an internal loopback VNC port that does not collide with the external Web port
resolve_vnc_internal_port() {
    local external_port="$1"
    local candidate="${2:-5901}"

    if [[ "${candidate}" != "${external_port}" ]]; then
        printf "%s" "${candidate}"
        return 0
    fi

    local p
    for (( p = 5901; p <= 5999; p++ )); do
        if [[ "${p}" != "${external_port}" ]] && ! is_port_in_use "${p}"; then
            printf "%s" "${p}"
            return 0
        fi
    done

    # Fallback port if 5901..5999 are all occupied
    if [[ "${external_port}" == "5901" ]]; then
        printf "15901"
    else
        printf "5901"
    fi
}

validate_username() {
    local user="${1:-}"
    if [[ -z "${user}" || "${user}" == "root" ]]; then
        return 1
    fi
    if [[ ! "${user}" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; then
        return 1
    fi
    return 0
}

validate_password() {
    local pass="${1:-}"
    if [[ -z "${pass}" ]] || (( ${#pass} < 6 )); then
        return 1
    fi
    # Reject newlines and colons (colons break chpasswd format)
    if [[ "${pass}" == *:* ]] || [[ "${pass}" == *$'\n'* ]] || [[ "${pass}" == *$'\r'* ]]; then
        return 1
    fi
    return 0
}

validate_swap_gb() {
    local swap="${1:-}"
    [[ "${swap}" =~ ^[0-9]+$ ]] && (( swap >= 0 && swap <= 64 ))
}

validate_resolution() {
    local res="${1:-}"
    [[ "${res}" =~ ^[0-9]{3,4}x[0-9]{3,4}$ ]]
}

default_port_for_conn() {
    case "${1:-xrdp}" in
        xrdp) echo "33899" ;;
        vnc)  echo "59011" ;;
        web)  echo "6080" ;;
        *)    echo "33899" ;;
    esac
}

# ------------------------------------------------------------------------------
# Config Persistence (NEVER stores plaintext passwords)
# ------------------------------------------------------------------------------
save_config() {
    install -d -m 0750 "${DVC_CONFIG_DIR}"
    local tmp_cfg="${DVC_CONFIG_FILE}.tmp"
    # shellcheck disable=SC2153
    cat > "${tmp_cfg}" <<EOF
# DVC-Fast deployment metadata (auto-generated; do NOT store plaintext passwords here)
DVC_VERSION='${DVC_VERSION}'
DEPLOY_MODE='${DEPLOY_MODE}'
DESKTOP_UI='${DESKTOP_UI}'
CONN_MODE='${CONN_MODE}'
BIND_ADDR='${BIND_ADDR}'
PORT='${PORT}'
VNC_INTERNAL_PORT='${VNC_INTERNAL_PORT:-5901}'
RDP_USER='${RDP_USER}'
GRANT_SUDO='${GRANT_SUDO}'
SWAP_SIZE_GB='${SWAP_SIZE_GB}'
INSTALL_FIREFOX='${INSTALL_FIREFOX}'
ENABLE_DUMMY_AUDIO='${ENABLE_DUMMY_AUDIO}'
WEB_TLS='${WEB_TLS}'
VNC_RESOLUTION='${VNC_RESOLUTION}'
HOST_OS_ID='${HOST_OS_ID}'
HOST_OS_VERSION='${HOST_OS_VERSION}'
DOCKER_BASE_IMAGE='${DOCKER_BASE_IMAGE:-}'
INSTALL_TIME='$(date -u +"%Y-%m-%dT%H:%M:%SZ")'
EOF
    chmod 600 "${tmp_cfg}"
    mv "${tmp_cfg}" "${DVC_CONFIG_FILE}"
}

load_config() {
    if [[ ! -r "${DVC_CONFIG_FILE}" ]]; then
        return 1
    fi
    # shellcheck source=/dev/null
    source "${DVC_CONFIG_FILE}"
    return 0
}
