#!/usr/bin/env bash
# ==============================================================================
# DVC-Fast Local & CI Linter
# Checks LF line endings, Bash syntax (bash -n), ShellCheck, and anti-patterns.
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}"

SHELL_FILES=(
    install.sh
    bin/dvc-fast
    docker/entrypoint.sh
    docker/dvc-set-password.sh
    scripts/bootstrap.sh
    scripts/lint.sh
    lib/common.sh
    lib/i18n.sh
    lib/caddy.sh
    lib/instances.sh
    lib/tui.sh
    lib/swap.sh
    lib/user.sh
    lib/browser.sh
    lib/audio.sh
    lib/desktop.sh
    lib/conn_xrdp.sh
    lib/conn_vnc.sh
    lib/conn_web.sh
    lib/docker_mode.sh
    lib/firewall.sh
    lib/verify.sh
    lib/uninstall.sh
    lib/updater.sh
)

echo ">>> [1/4] Checking LF line endings..."
crlf_found=0
for f in "${SHELL_FILES[@]}" docker/Dockerfile; do
    if grep -q $'\r' "${f}"; then
        echo "[FAIL] CRLF line ending detected in: ${f}" >&2
        crlf_found=1
    fi
done
if (( crlf_found != 0 )); then
    exit 1
fi
echo "[ OK ] All files use LF line endings."

echo ">>> [2/4] Checking Bash syntax (bash -n)..."
for f in "${SHELL_FILES[@]}"; do
    bash -n "${f}"
done
echo "[ OK ] Bash syntax check passed for all ${#SHELL_FILES[@]} scripts."

echo ">>> [3/4] Checking prohibited anti-patterns (pipe into grep -q under pipefail)..."
bad_pipe=0
for f in "${SHELL_FILES[@]}"; do
    if [[ "${f}" == "scripts/lint.sh" ]]; then
        continue
    fi
    if grep -En '\|[[:space:]]*grep[[:space:]]+[^#]*-q' "${f}"; then
        echo "[FAIL] Avoid piping into grep -q under pipefail in: ${f}" >&2
        bad_pipe=1
    fi
done
if (( bad_pipe != 0 )); then
    exit 1
fi
echo "[ OK ] No pipe-to-grep-q anti-patterns found."

echo ">>> [4/4] Running ShellCheck (if installed)..."
if command -v shellcheck >/dev/null 2>&1; then
    shellcheck -x "${SHELL_FILES[@]}"
    echo "[ OK ] ShellCheck passed with zero warnings."
else
    echo "[SKIP] shellcheck is not installed locally; it will run in GitHub Actions CI."
fi
