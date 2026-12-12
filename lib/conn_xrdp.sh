#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: conn_xrdp.sh
# Configures xRDP with strict [Globals] awk state-machine patching, explicit
# IPv4 port syntax (IPv6-disabled compatible), and ssl-cert permission fix.
# ==============================================================================

if [[ -n "${_DVC_CONN_XRDP_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_CONN_XRDP_LOADED=1

# Safely set key=value inside a specific INI section; inserts before the next
# section (or EOF) if key does not already exist in that section.
ini_set_section_key() {
    local file="$1"
    local section="$2"
    local key="$3"
    local value="$4"

    cp -a "${file}" "${file}.bak.$(date +%Y%m%d_%H%M%S)"

    awk -v sec="[${section}]" -v k="${key}" -v v="${value}" '
    BEGIN { in_sec=0; done=0 }
    /^\[.*\]/ {
        if (in_sec && !done) {
            print k "=" v
            done=1
        }
        in_sec = ($0 == sec)
        print
        next
    }
    in_sec && $0 ~ ("^" k "=") && !done {
        print k "=" v
        done=1
        next
    }
    { print }
    END {
        if (in_sec && !done) {
            print k "=" v
        }
    }
    ' "${file}" > "${file}.tmp" && mv "${file}.tmp" "${file}"
}

format_xrdp_port_spec() {
    local bind_addr="$1"
    local port="$2"
    if [[ "${bind_addr}" == "127.0.0.1" ]]; then
        printf "tcp://.:%s" "${port}"
    elif [[ "${bind_addr}" == "0.0.0.0" ]]; then
        printf "tcp://:%s" "${port}"
    else
        printf "tcp://%s:%s" "${bind_addr}" "${port}"
    fi
}

setup_conn_xrdp() {
    local bind_addr="$1"
    local port="$2"

    log_step "配置 xRDP 遠端桌面服務 (${bind_addr}:${port})"

    # Stop VNC / noVNC services if switching from another mode
    local old_unit
    for old_unit in dvc-novnc.service dvc-vnc.service; do
        if unit_exists "${old_unit}"; then
            systemctl disable --now "${old_unit}" >/dev/null 2>&1 || true
        fi
    done

    apt_update_once
    apt-get install "${APT_OPTS[@]}" xrdp xorgxrdp

    # Fix Ubuntu/Debian black screen / immediate disconnect caused by SSL key permissions
    if getent group ssl-cert >/dev/null 2>&1; then
        usermod -aG ssl-cert xrdp
    fi

    local xrdp_port_spec
    xrdp_port_spec="$(format_xrdp_port_spec "${bind_addr}" "${port}")"

    ini_set_section_key /etc/xrdp/xrdp.ini "Globals" "port" "${xrdp_port_spec}"

    if [[ -f /etc/xrdp/sesman.ini ]]; then
        ini_set_section_key /etc/xrdp/sesman.ini "Globals" "ListenAddress" "127.0.0.1"
    fi

    systemctl enable xrdp-sesman xrdp >/dev/null 2>&1
    systemctl restart xrdp-sesman xrdp

    log_ok "xRDP 已設定為 port=${xrdp_port_spec} 並重新啟動完成。"
}
