#!/usr/bin/env bash
# tests/check-no-missing-tool-calls.sh — workbench-desktop
# Plain bash, numbered OK:/FAIL: checks, matching workbench-core's
# tests/check-*.sh convention (no framework). No network, no root.
#
# On a host without flatpak, the gearlever availability check (run by the
# module's getter at shell start) and the gearlever wrapper must not run
# flatpak. Running a missing command reaches the distro's command-not-found
# handler, and on Fedora that asks the user to install the package.
# The check installs its own handler that logs the name, because the call's
# own 2>/dev/null would hide a stderr message.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
DESKTOP_SH="${REPO_ROOT}/shell/desktop.sh"

FAILED=0
check_no=0
ok()   { check_no=$((check_no + 1)); echo "OK:   [$check_no] $*"; }
fail() { check_no=$((check_no + 1)); echo "FAIL: [$check_no] $*"; FAILED=$((FAILED + 1)); }

WORK="$(mktemp -d)" || { echo "FAIL: mktemp -d failed"; exit 1; }
trap 'rm -rf "${WORK}"' EXIT

# A PATH that holds bash and nothing else: no flatpak, no gearlever.
BARE_BIN="${WORK}/bare-bin"
mkdir -p "${BARE_BIN}"
ln -s "$(command -v bash)" "${BARE_BIN}/bash"

# A PATH with a flatpak stub that reports Gear Lever installed in user scope.
STUB_BIN="${WORK}/stub-bin"
mkdir -p "${STUB_BIN}"
ln -s "$(command -v bash)" "${STUB_BIN}/bash"
printf '#!%s\n[ "$1" = info ] && [ "$2" = "--user" ] && exit 0\nexit 1\n' "$(command -v bash)" > "${STUB_BIN}/flatpak"
chmod +x "${STUB_BIN}/flatpak"

# run_in_fresh_bash <path-dir> <command...>
# Sources shell/desktop.sh in a new bash with a logging command-not-found
# handler, runs the command, prints "rc=<n>" then the logged names.
run_in_fresh_bash() {
    local path_dir="$1"
    shift
    local log="${WORK}/cnf.log"
    : > "${log}"
    env -i PATH="${path_dir}" HOME="${WORK}" CNF_LOG="${log}" DESKTOP_SH="${DESKTOP_SH}" \
        bash -c '
            command_not_found_handle() { echo "$1" >> "${CNF_LOG}"; return 127; }
            _wb_availability_needs() { :; }
            source "${DESKTOP_SH}"
            "$@" >/dev/null 2>&1
            echo "rc=$?"
        ' bash "$@"
    echo "missing: $(tr '\n' ' ' < "${log}")"
}

# ── No flatpak on the host ───────────────────────────────────────────────────
out="$(run_in_fresh_bash "${BARE_BIN}" _gearlever-available)"
if [[ "${out}" == *"rc=1"* ]]; then
    ok "no flatpak: _gearlever-available reports not available"
else
    fail "no flatpak: _gearlever-available should return 1, got: ${out}"
fi
if [[ "${out}" == *"missing: "$'\n'* || "${out}" == *"missing: " ]]; then
    ok "no flatpak: _gearlever-available ran no missing command"
else
    fail "no flatpak: _gearlever-available ran a missing command: ${out}"
fi

out="$(run_in_fresh_bash "${BARE_BIN}" gearlever --list-installed)"
if [[ "${out}" == *"rc=127"* ]]; then
    ok "no flatpak: the gearlever wrapper returns 127"
else
    fail "no flatpak: the gearlever wrapper should return 127, got: ${out}"
fi
if [[ "${out}" == *"missing: " ]]; then
    ok "no flatpak: the gearlever wrapper ran no missing command"
else
    fail "no flatpak: the gearlever wrapper ran a missing command: ${out}"
fi

# distro-update calls this on every run, with or without Gear Lever.
out="$(run_in_fresh_bash "${BARE_BIN}" gearlever-update --if-installed)"
if [[ "${out}" == *"rc=0"* && "${out}" == *"missing: " ]]; then
    ok "no flatpak: gearlever-update --if-installed returns 0 and ran no missing command"
else
    fail "no flatpak: gearlever-update --if-installed should return 0 and run nothing missing, got: ${out}"
fi

out="$(run_in_fresh_bash "${BARE_BIN}" gearlever-update)"
if [[ "${out}" == *"rc=127"* && "${out}" == *"missing: " ]]; then
    ok "no flatpak: gearlever-update returns 127 and ran no missing command"
else
    fail "no flatpak: gearlever-update should return 127 and run nothing missing, got: ${out}"
fi

# ── flatpak present: behaviour unchanged ─────────────────────────────────────
out="$(run_in_fresh_bash "${STUB_BIN}" _gearlever-available)"
if [[ "${out}" == *"rc=0"* ]]; then
    ok "flatpak with Gear Lever installed: _gearlever-available reports available"
else
    fail "flatpak with Gear Lever installed: expected rc=0, got: ${out}"
fi

echo
echo "==============================="
echo "Total OK/FAIL checks: ${check_no}, failed: ${FAILED}"
echo "==============================="
[[ "${FAILED}" -eq 0 ]]
