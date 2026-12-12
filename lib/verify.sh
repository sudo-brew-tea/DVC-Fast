#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: verify.sh
# Post-deployment self-checks (service state, exact bind address/port,
# native Firefox check) and connection instructions summary.
# ==============================================================================

if [[ -n "${_DVC_VERIFY_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_VERIFY_LOADED=1

verify_listen_socket() {
    local expected_bind="$1"
    local expected_port="$2"

    local ss_out listen_addr=""
    local attempt
    for attempt in 1 2 3 4 5; do
        ss_out="$(ss -H -ltn 2>/dev/null || true)"
        listen_addr="$(awk -v p=":${expected_port}$" '$4 ~ p {print $4; exit}' <<< "${ss_out}")"
        if [[ -n "${listen_addr}" ]]; then
            break
        fi
        sleep 1
    done

    if [[ -z "${listen_addr}" ]]; then
        log_err "[自檢失敗] 連接埠 ${expected_port} 未處於監聽狀態！"
        return 1
    fi

    # Verify localhost binding didn't accidentally expose publicly
    if [[ "${expected_bind}" == "127.0.0.1" ]] && [[ "${listen_addr}" != "127.0.0.1:${expected_port}" ]]; then
        log_err "[安全自檢失敗] 預期僅綁定 127.0.0.1:${expected_port}，但實際監聽於 ${listen_addr}！"
        return 1
    fi

    log_ok "[自檢 1/3] 服務已正常監聽於 ${listen_addr}"
    return 0
}

verify_deployment() {
    log_step "執行部署結果自檢"
    sleep 2

    # 1. Verify listening socket & bind address
    if ! verify_listen_socket "${BIND_ADDR}" "${PORT}"; then
        if [[ "${DEPLOY_MODE}" == "docker" ]]; then
            log_err "請執行 docker logs dvc-fast --tail 40 排查原因。"
        else
            log_err "請執行 dvc-fast logs 排查服務日誌。"
        fi
        return 1
    fi

    # 2. Verify backend service health
    if [[ "${DEPLOY_MODE}" == "docker" ]]; then
        local running_state
        running_state="$(docker inspect -f '{{.State.Running}}' dvc-fast 2>/dev/null || echo false)"
        if [[ "${running_state}" != "true" ]]; then
            log_err "[自檢 2/3] Docker 容器 dvc-fast 未處於運行狀態！"
            return 1
        fi
        log_ok "[自檢 2/3] Docker 容器 dvc-fast 運行正常"
    else
        case "${CONN_MODE}" in
            xrdp)
                if systemctl is-active --quiet xrdp && systemctl is-active --quiet xrdp-sesman; then
                    log_ok "[自檢 2/3] xrdp 與 xrdp-sesman 服務均正常運行"
                else
                    log_err "[自檢 2/3] xrdp 或 xrdp-sesman 服務未啟動！"
                    return 1
                fi
                ;;
            vnc)
                if systemctl is-active --quiet dvc-vnc.service; then
                    log_ok "[自檢 2/3] dvc-vnc.service (TigerVNC) 正常運行"
                else
                    log_err "[自檢 2/3] dvc-vnc.service 未啟動！"
                    return 1
                fi
                ;;
            web)
                if systemctl is-active --quiet dvc-vnc.service && systemctl is-active --quiet dvc-novnc.service; then
                    log_ok "[自檢 2/3] dvc-vnc 與 dvc-novnc (noVNC) 服務均正常運行"
                else
                    log_err "[自檢 2/3] dvc-vnc 或 dvc-novnc 服務未啟動！"
                    return 1
                fi
                ;;
        esac
    fi

    # 3. Verify native .deb Firefox (not Snap)
    if [[ "${INSTALL_FIREFOX}" == "true" ]]; then
        if [[ "${DEPLOY_MODE}" == "docker" ]]; then
            if docker exec dvc-fast bash -c 'command -v firefox >/dev/null 2>&1 || command -v firefox-esr >/dev/null 2>&1'; then
                log_ok "[自檢 3/3] 容器內原生 .deb 版 Firefox 已就緒"
            else
                log_warn "[自檢 3/3] 容器內未偵測到 Firefox，請檢查建置日誌。"
            fi
        else
            if (dpkg -s firefox >/dev/null 2>&1 || dpkg -s firefox-esr >/dev/null 2>&1) \
                && ! (command -v snap >/dev/null 2>&1 && snap list firefox >/dev/null 2>&1); then
                log_ok "[自檢 3/3] 已確認安裝原生 .deb 版 Firefox（非 Snap）"
            else
                log_warn "[自檢 3/3] Firefox 套件狀態異常，請執行 dpkg -s firefox 確認。"
            fi
        fi
    else
        log_ok "[自檢 3/3] 已依設定略過 Firefox 安裝"
    fi

    return 0
}

print_connection_info() {
    local show_pass="${1:-}"
    local pub_ip
    pub_ip="$(get_public_ip)"

    local web_scheme="http"
    [[ "${WEB_TLS:-false}" == "true" ]] && web_scheme="https"

    printf "\n%b================================================================%b\n" "${C_GREEN}" "${C_NC}"
    printf "%b DVC-Fast 部署完成！遠端連線資訊如下：%b\n" "${C_BOLD}${C_GREEN}" "${C_NC}"
    printf "%b================================================================%b\n" "${C_GREEN}" "${C_NC}"
    printf "  部署模式 / UI  : %b%s / %s%b\n" "${C_YELLOW}" "${DEPLOY_MODE}" "${DESKTOP_UI}" "${C_NC}"
    printf "  連線協定       : %b%s%b\n" "${C_YELLOW}" "${CONN_MODE}" "${C_NC}"

    if [[ "${BIND_ADDR}" == "127.0.0.1" ]]; then
        local local_fwd_port="13389"
        [[ "${CONN_MODE}" == "vnc" ]] && local_fwd_port="15901"
        [[ "${CONN_MODE}" == "web" ]] && local_fwd_port="16080"

        printf "  安全模式       : %b純本機監聽（需先在本機建立 SSH 通道）%b\n" "${C_YELLOW}" "${C_NC}"
        printf "  本機建立通道   : %bssh -N -L %s:127.0.0.1:%s root@%s -p <SSH埠>%b\n" \
            "${C_CYAN}" "${local_fwd_port}" "${PORT}" "${pub_ip}" "${C_NC}"
        case "${CONN_MODE}" in
            xrdp)
                printf "  遠端桌面位址   : %b127.0.0.1:%s%b (Session: Xorg)\n" "${C_YELLOW}" "${local_fwd_port}" "${C_NC}"
                ;;
            vnc)
                printf "  VNC 連線位址   : %b127.0.0.1:%s%b\n" "${C_YELLOW}" "${local_fwd_port}" "${C_NC}"
                ;;
            web)
                printf "  瀏覽器開啟網址 : %b%s://127.0.0.1:%s/%b\n" "${C_YELLOW}" "${web_scheme}" "${local_fwd_port}" "${C_NC}"
                ;;
        esac
    else
        case "${CONN_MODE}" in
            xrdp)
                printf "  遠端桌面位址   : %b%s:%s%b (Session: Xorg)\n" "${C_YELLOW}" "${pub_ip}" "${PORT}" "${C_NC}"
                ;;
            vnc)
                printf "  VNC 連線位址   : %b%s:%s%b\n" "${C_YELLOW}" "${pub_ip}" "${PORT}" "${C_NC}"
                ;;
            web)
                printf "  瀏覽器開啟網址 : %b%s://%s:%s/%b\n" "${C_YELLOW}" "${web_scheme}" "${pub_ip}" "${PORT}" "${C_NC}"
                ;;
        esac
    fi

    printf "  使用者名稱     : %b%s%b\n" "${C_YELLOW}" "${RDP_USER}" "${C_NC}"
    if [[ -n "${show_pass}" ]]; then
        printf "  登入密碼       : %b%s%b\n" "${C_YELLOW}" "${show_pass}" "${C_NC}"
        if [[ "${CONN_MODE}" == "vnc" || "${CONN_MODE}" == "web" ]] && (( ${#show_pass} > 8 )); then
            printf "  %b[提示] VNC 協定驗證僅使用密碼前 8 碼：%s%b\n" "${C_YELLOW}" "${show_pass:0:8}" "${C_NC}"
        fi
    else
        printf "  登入密碼       : %b(已隱藏；如需重設請執行 sudo dvc-fast passwd)%b\n" "${C_DIM}" "${C_NC}"
    fi

    if [[ "${CONN_MODE}" == "web" && "${WEB_TLS:-false}" == "true" ]]; then
        printf "  %b[提示] 首次開啟自簽 HTTPS 頁面時，請於瀏覽器點選「進階 -> 繼續前往」。%b\n" "${C_DIM}" "${C_NC}"
    fi
    printf "  日常管理指令   : %bsudo dvc-fast%b\n" "${C_CYAN}" "${C_NC}"
    printf "  記憶體狀態     :\n"
    free -h | sed 's/^/    /'
    printf "%b================================================================%b\n" "${C_GREEN}" "${C_NC}"
}
