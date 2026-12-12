#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Library: swap.sh
# Safe, idempotent Swap provisioning with OOM guard and swappiness tuning.
# ==============================================================================

if [[ -n "${_DVC_SWAP_LOADED:-}" ]]; then
    return 0
fi
readonly _DVC_SWAP_LOADED=1

setup_swap() {
    local target_gb="${1:-0}"
    log_step "設定虛擬記憶體 Swap（目標：${target_gb} GB）"

    if (( target_gb == 0 )); then
        log_ok "SWAP_SIZE_GB 為 0，略過 Swap 建立並維持現有系統設定。"
        return 0
    fi

    local target_mb=$((target_gb * 1024))
    local cur_swap_mb avail_mem_mb
    cur_swap_mb="$(free -m | awk '/^Swap:/ {print $2}')"
    avail_mem_mb="$(free -m | awk '/^Mem:/ {print $7}')"
    cur_swap_mb="${cur_swap_mb:-0}"
    avail_mem_mb="${avail_mem_mb:-0}"

    if (( cur_swap_mb >= target_mb - 128 )); then
        log_ok "系統目前已有約 ${cur_swap_mb} MB Swap，已達目標值 (${target_mb} MB)，無需重建。"
    else
        # Measure swap usage specifically belonging to /swapfile before swapoff
        local swapfile_active=false
        local swapfile_used_mb=0
        if [[ -r /proc/swaps ]] && grep -q '^/swapfile ' /proc/swaps 2>/dev/null; then
            swapfile_active=true
            swapfile_used_mb="$(awk '$1 == "/swapfile" {printf "%d", $4/1024}' /proc/swaps)"
            swapfile_used_mb="${swapfile_used_mb:-0}"
        fi

        if [[ "${swapfile_active}" == "true" ]]; then
            if (( avail_mem_mb <= swapfile_used_mb + 150 )); then
                die "可用實體記憶體 (${avail_mem_mb} MB) 不足以安全卸載使用中的 /swapfile (${swapfile_used_mb} MB)，為避免觸發 OOM 已中止。"
            fi
            log_info "安全卸載既有的 /swapfile（目前使用 ${swapfile_used_mb} MB）..."
            swapoff /swapfile
        fi

        # Account for any other existing swap devices or partitions
        local remaining_swap_mb create_mb
        remaining_swap_mb="$(free -m | awk '/^Swap:/ {print $2}')"
        remaining_swap_mb="${remaining_swap_mb:-0}"
        create_mb=$((target_mb - remaining_swap_mb))
        if (( create_mb < 256 )); then
            create_mb=256
        fi

        rm -f /swapfile
        log_info "正在建立 ${create_mb} MB 的 /swapfile..."
        if ! fallocate -l "${create_mb}M" /swapfile 2>/dev/null; then
            log_info "fallocate 不支援當前檔案系統，改用 dd 建立..."
            dd if=/dev/zero of=/swapfile bs=1M count="${create_mb}" status=progress
        fi

        chmod 600 /swapfile
        mkswap /swapfile >/dev/null
        swapon /swapfile

        if ! grep -q '^/swapfile ' /etc/fstab 2>/dev/null; then
            printf '/swapfile none swap sw 0 0\n' >> /etc/fstab
        fi
        log_ok "Swap 已成功擴充（總計：$(free -m | awk '/^Swap:/ {print $2}') MB）。"
    fi

    # Apply vm.swappiness=20 via sysctl.d for idempotency
    if [[ -d /etc/sysctl.d ]]; then
        printf 'vm.swappiness=20\n' > /etc/sysctl.d/99-dvc-fast.conf
        sysctl -p /etc/sysctl.d/99-dvc-fast.conf >/dev/null 2>&1 || true
        log_ok "已調整 vm.swappiness=20（優先使用實體記憶體，降低磁碟 I/O 卡頓）。"
    fi
}
