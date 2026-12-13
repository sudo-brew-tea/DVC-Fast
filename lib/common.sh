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

readonly DVC_VERSION="1.1.0"
readonly DVC_REPO_SLUG="sudo-brew-tea/DVC-Fast"
readonly DVC_INSTALL_DIR="/opt/dvc-fast"
readonly DVC_CONFIG_DIR="/etc/dvc-fast"
readonly DVC_GLOBAL_CONFIG="/etc/dvc-fast/global.env"
readonly DVC_CONFIG_FILE="/etc/dvc-fast/config.env"
readonly DVC_INSTANCES_DIR="/etc/dvc-fast/instances"
readonly DVC_CERT_DIR="/etc/dvc-fast/certs"
readonly DVC_CLI_LINK="/usr/local/bin/dvc-fast"
readonly DVC_CLI_LINK_UPPER="/usr/local/bin/DVC-Fast"
readonly DVC_DOCKER_DIR="/opt/dvc-fast/docker-runtime"
readonly DVC_DOCKER_INSTANCES_DIR="/opt/dvc-fast/instances"
readonly DVC_DATA_DIR="/opt/dvc-fast/data"
readonly DVC_DATA_INSTANCES_DIR="/opt/dvc-fast/data/instances"
readonly DVC_CADDY_SNIPPETS_DIR="/etc/caddy/dvc-fast.d"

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
        die "Root privilege required. Please run with sudo (e.g. sudo DVC-Fast)."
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
        log_info "Updating APT package index..."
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
        die "Cannot read /etc/os-release; unsupported operating system."
    fi

    # shellcheck source=/dev/null
    source /etc/os-release

    HOST_OS_ID="${ID:-unknown}"
    HOST_OS_VERSION="${VERSION_ID:-unknown}"
    HOST_OS_CODENAME="${VERSION_CODENAME:-unknown}"
    HOST_OS_PRETTY="${PRETTY_NAME:-${HOST_OS_ID} ${HOST_OS_VERSION}}"
    HOST_ARCH="$(dpkg --print-architecture 2>/dev/null || uname -m)"

    local os_id_like="${ID_LIKE:-}"
    local is_apt_family=false
    if [[ "${HOST_OS_ID}" == "ubuntu" || "${HOST_OS_ID}" == "debian" ]] \
        || [[ "${os_id_like}" == *"ubuntu"* || "${os_id_like}" == *"debian"* ]]; then
        if command -v apt-get >/dev/null 2>&1; then
            is_apt_family=true
        fi
    fi

    if [[ "${is_apt_family}" != "true" ]]; then
        if [[ "${force_os}" == "true" ]]; then
            log_warn "Non-APT/Debian system detected (${HOST_OS_PRETTY}); continuing due to --force-os."
        else
            die "APT-based Linux required (detected: ${HOST_OS_PRETTY}). Pass --force-os to override."
        fi
    elif [[ "${HOST_OS_ID}" != "ubuntu" ]]; then
        log_warn "Detected ${HOST_OS_PRETTY}: environment testing was conducted only on Ubuntu; please verify compatibility on your own."
    fi
}

get_total_ram_mb() {
    awk '/^MemTotal:/ {printf "%d", $2/1024}' /proc/meminfo 2>/dev/null || echo "0"
}

get_used_ram_mb() {
    free -m 2>/dev/null | awk '/^Mem:/ {print $3}' || echo "0"
}

get_total_swap_mb() {
    awk '/^SwapTotal:/ {printf "%d", $2/1024}' /proc/meminfo 2>/dev/null || echo "0"
}

get_used_swap_mb() {
    free -m 2>/dev/null | awk '/^Swap:/ {print $3}' || echo "0"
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
        die "Unable to generate a random password; please set one manually."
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

validate_web_tls_mode() {
    case "${1:-}" in
        none|selfsigned|domain|ip-cert) return 0 ;;
        *) return 1 ;;
    esac
}

validate_ipv4() {
    local ip="${1:-}"
    [[ "${ip}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]
}

validate_domain() {
    local dom="${1:-}"
    # Basic RFC-1123 hostname check (must contain at least one dot, no spaces or schemes)
    [[ "${dom}" =~ ^([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,63}$ ]]
}

validate_bind_addr() {
    case "${1:-}" in
        0.0.0.0|127.0.0.1) return 0 ;;
        *)
            validate_ipv4 "${1:-}"
            return $?
            ;;
    esac
}

validate_port() {
    local port="${1:-}"
    local allow_443="${2:-false}"
    if [[ ! "${port}" =~ ^[0-9]+$ ]]; then
        return 1
    fi
    if [[ "${allow_443}" == "true" && "${port}" -eq 443 ]]; then
        return 0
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

    if [[ "${external_port}" == "5901" ]]; then
        printf "15901"
    else
        printf "5901"
    fi
}

# Allocate a free loopback port for Caddy -> noVNC backend proxying
allocate_web_backend_port() {
    local preferred="${1:-16080}"
    local exclude_port="${2:-}"

    if [[ -n "${preferred}" && "${preferred}" != "${exclude_port}" ]] \
        && ! is_port_in_use "${preferred}"; then
        printf "%s" "${preferred}"
        return 0
    fi

    local p
    for (( p = 16080; p <= 16999; p++ )); do
        if [[ "${p}" != "${exclude_port}" ]] && ! is_port_in_use "${p}"; then
            printf "%s" "${p}"
            return 0
        fi
    done

    die "No available loopback port found in range 16080-16999."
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

# Derive legacy boolean WEB_TLS from WEB_TLS_MODE (and vice versa for v1.0.0 compatibility)
sync_web_tls_vars() {
    if [[ -z "${WEB_TLS_MODE:-}" ]]; then
        if [[ "${CONN_MODE:-}" == "web" ]]; then
            if [[ "${WEB_TLS:-false}" == "true" ]]; then
                WEB_TLS_MODE="selfsigned"
            else
                WEB_TLS_MODE="none"
            fi
        else
            WEB_TLS_MODE="none"
        fi
    fi

    if [[ "${WEB_TLS_MODE}" == "none" ]]; then
        WEB_TLS="false"
    else
        WEB_TLS="true"
    fi
}

# ------------------------------------------------------------------------------
# Global & Native Config Persistence (NEVER stores plaintext passwords)
# ------------------------------------------------------------------------------
save_global_config() {
    install -d -m 0750 "${DVC_CONFIG_DIR}"
    local tmp_cfg="${DVC_GLOBAL_CONFIG}.tmp"
    cat > "${tmp_cfg}" <<EOF
# DVC-Fast global preferences (auto-generated)
DVC_LANG='${DVC_LANG:-en}'
DVC_ACTIVE_MODE='${DVC_ACTIVE_MODE:-none}'
DVC_CURRENT_INSTANCE='${DVC_CURRENT_INSTANCE:-}'
EOF
    chmod 600 "${tmp_cfg}"
    mv "${tmp_cfg}" "${DVC_GLOBAL_CONFIG}"
}

load_global_config() {
    if [[ ! -r "${DVC_GLOBAL_CONFIG}" ]]; then
        return 1
    fi
    # shellcheck source=/dev/null
    source "${DVC_GLOBAL_CONFIG}"
    return 0
}

save_config() {
    sync_web_tls_vars
    install -d -m 0750 "${DVC_CONFIG_DIR}"
    local tmp_cfg="${DVC_CONFIG_FILE}.tmp"
    # shellcheck disable=SC2153
    cat > "${tmp_cfg}" <<EOF
# DVC-Fast deployment metadata (auto-generated; do NOT store plaintext passwords here)
DVC_VERSION='${DVC_VERSION}'
INSTANCE_NAME='${INSTANCE_NAME:-native}'
DEPLOY_MODE='${DEPLOY_MODE}'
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
    mv "${tmp_cfg}" "${DVC_CONFIG_FILE}"
}

load_config() {
    if [[ ! -r "${DVC_CONFIG_FILE}" ]]; then
        return 1
    fi
    # shellcheck source=/dev/null
    source "${DVC_CONFIG_FILE}"
    sync_web_tls_vars
    return 0
}
