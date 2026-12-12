#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Container Helper: dvc-set-password.sh
# Reads "username:password" from stdin so secrets never appear in env/ps/compose.
# Updates both Linux shadow password (and hashed backup) and VNC passwd file.
# ==============================================================================
set -euo pipefail

IFS= read -r cred_line
if [[ "${cred_line}" != *:* ]]; then
    echo "[ERR] Invalid input format (expected user:password on stdin)." >&2
    exit 1
fi

target_user="${cred_line%%:*}"
target_pass="${cred_line#*:}"

if ! id "${target_user}" >/dev/null 2>&1; then
    echo "[ERR] User does not exist in container: ${target_user}" >&2
    exit 1
fi

# 1. Update Linux shadow password
printf '%s:%s\n' "${target_user}" "${target_pass}" | chpasswd

# Persist ONLY the salted shadow hash (never plaintext) across container recreates
install -d -m 0700 /var/lib/dvc-fast
shadow_hash="$(awk -F: -v u="${target_user}" '$1 == u {print $2; exit}' /etc/shadow)"
if [[ -n "${shadow_hash}" ]]; then
    printf '%s\n' "${shadow_hash}" > /var/lib/dvc-fast/shadow.hash
    chmod 600 /var/lib/dvc-fast/shadow.hash
fi

# 2. Update TigerVNC password file if tigervncpasswd / vncpasswd is installed
vncpasswd_bin=""
if command -v tigervncpasswd >/dev/null 2>&1; then
    vncpasswd_bin="tigervncpasswd"
elif command -v vncpasswd >/dev/null 2>&1; then
    vncpasswd_bin="vncpasswd"
fi

if [[ -n "${vncpasswd_bin}" ]]; then
    user_home="$(getent passwd "${target_user}" | cut -d: -f6)"
    install -d -m 0700 -o "${target_user}" -g "${target_user}" "${user_home}/.vnc"
    printf '%s\n' "${target_pass}" | "${vncpasswd_bin}" -f > "${user_home}/.vnc/passwd"
    chmod 600 "${user_home}/.vnc/passwd"
    chown "${target_user}:${target_user}" "${user_home}/.vnc/passwd"
fi
