#!/usr/bin/env bash
# tests/check-appimages.sh — workbench-desktop
# Checks shell/appimages.sh (install-gearlever and the Gear Lever-managed
# AppImage installers, D146) against a fake Gear Lever CLI and a fake
# flatpak, plus the gearlever wrapper in shell/desktop.sh. Plain bash,
# numbered OK:/FAIL: checks; no network, no root, no real Flatpak.
#
# The fake Gear Lever keeps its state in files: one "name|path|manager" line
# per integrated AppImage, and the paths with an update available. It
# answers the CLI calls appimages.sh makes, printing JSON the way Gear Lever
# 4.6.x does (schema_version 1, json.dumps default separators).
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

FAILED=0
check_no=0
ok()   { check_no=$((check_no + 1)); echo "OK:   [$check_no] $*"; }
fail() { check_no=$((check_no + 1)); echo "FAIL: [$check_no] $*"; FAILED=$((FAILED + 1)); }

WORK="$(mktemp -d)" || { echo "FAIL: mktemp -d failed"; exit 1; }
trap 'rm -rf "${WORK}"' EXIT

export HOME="${WORK}/home"
export XDG_CACHE_HOME="${HOME}/.cache"
APPIMAGES="${HOME}/AppImages"
STAGE_ROOT="${XDG_CACHE_HOME}/workbench/appimages"

STATE="${WORK}/gl-installed"   # name|path|manager
UPDATES="${WORK}/gl-updates"   # one path per line
CALLS="${WORK}/calls"          # every external call, one per line
LOG="${WORK}/log"              # log_* output

# Knobs each case sets (reset_state puts them back).
reset_state() {
    : > "${STATE}"; : > "${UPDATES}"; : > "${CALLS}"; : > "${LOG}"
    rm -rf "${APPIMAGES}" "${XDG_CACHE_HOME}"
    mkdir -p "${APPIMAGES}"
    FLATPAK_PRESENT="true"     # flatpak on PATH
    FLATHUB="true"             # a flathub remote configured
    GL_SCOPE="user"            # Gear Lever Flatpak: user, system or none
    GL_JSON="true"             # false: Gear Lever older than 4.6.0
    GL_LIST_FAILS="false"      # --list-installed exits non-zero
    GL_OFFLINE="false"         # --list-updates fails its connection check
    GL_RUNNING="false"         # --update skips the app as running
    GL_UPDATE_FAILS="false"    # --update exits non-zero
    GL_MOVE="true"             # "move on integration"
    GL_INTEGRATE_NAME="Audacity"
    GL_SOURCE_STICKS="true"    # --set-update-source takes effect
    TEST_DIGEST="bb"
    API_JSON="${API_AUDACITY}"
    define_flatpak
}

# ── Stubs standing in for workbench-core's Core API ─────────────────────────
log_info()  { printf 'INFO %s\n' "$*" >> "${LOG}"; }
log_warn()  { printf 'WARN %s\n' "$*" >> "${LOG}"; }
log_error() { printf 'ERROR %s\n' "$*" >> "${LOG}"; }

_wb_gh_asset_digest() { printf '%s\n' "${TEST_DIGEST:-}"; }
# Same body as core's _wb_gh_release_asset_url (installers-common.sh, D90).
_wb_gh_release_asset_url() {
    printf '%s' "$1" \
        | grep -Eo '"browser_download_url": *"[^"]+"' \
        | sed -E 's/.*"(https[^"]+)"/\1/' \
        | grep -E "$2" \
        | head -1
}
_wb_fetch_verified() {
    printf 'fetch_verified %s %s\n' "$1" "$3" >> "${CALLS}"
    printf 'fake appimage\n' > "$2"
}
_download_file_robust() {
    printf 'download %s\n' "$1" >> "${CALLS}"
    printf 'fake appimage\n' > "$2"
}

API_AUDACITY='{"tag_name":"Audacity-4.0.1","assets":[
{"digest":"sha256:aa","browser_download_url":"https://example.invalid/Audacity-4.0.1/audacity-linux-4.0.1-aarch64.AppImage"},
{"digest":"sha256:bb","browser_download_url":"https://example.invalid/Audacity-4.0.1/audacity-linux-4.0.1-x86_64.AppImage"},
{"digest":"sha256:cc","browser_download_url":"https://example.invalid/Audacity-4.0.1/audacity-win-4.0.1-x86_64.msi"}]}'
API_JOPLIN_TWO='{"tag_name":"v9.0.0","assets":[
{"digest":"sha256:dd","browser_download_url":"https://example.invalid/v9.0.0/Joplin-9.0.0.AppImage"},
{"digest":"sha256:ee","browser_download_url":"https://example.invalid/v9.0.0/Joplin-9.0.0-arm64.AppImage"}]}'
curl() { printf 'curl %s\n' "$*" >> "${CALLS}"; printf '%s' "${API_JSON}"; }
ldconfig() { echo "libfuse.so.2 (libc6,x86-64) => /usr/lib64/libfuse.so.2"; }

# ── Fake Gear Lever ──────────────────────────────────────────────────────────
fake_entries_json() {
    local only_updates="${1:-false}" first="true" name path manager
    printf '['
    while IFS='|' read -r name path manager; do
        [[ -z "${path}" ]] && continue
        if [[ "${only_updates}" == "true" ]] && ! grep -qxF "${path}" "${UPDATES}"; then
            continue
        fi
        [[ "${first}" == "true" ]] || printf ', '
        first="false"
        if [[ -n "${manager}" ]]; then manager="\"${manager}\""; else manager="null"; fi
        printf '{"name": "%s", "path": "%s", "desktop_id": "gearlever_x.desktop", "current_version": "1.0", "available_version": null, "download_size": null, "manager": %s, "embedded_source": false, "running": false}' \
            "${name}" "${path}" "${manager}"
    done < "${STATE}"
    printf ']'
}

fake_gearlever() {
    printf 'gearlever %s\n' "$*" >> "${CALLS}"
    case "$1" in
        --list-installed)
            [[ "${GL_LIST_FAILS}" == "true" ]] && return 1
            if [[ "${GL_JSON}" != "true" ]]; then
                # Before 4.6.0: --json is ignored and a table is printed.
                while IFS='|' read -r name path manager; do
                    printf '%s   [1.0]   [%s]   %s\n' "${name}" "${manager:-UpdatesNotAvailable}" "${path}"
                done < "${STATE}"
                return 0
            fi
            printf '{"schema_version": 1, "installed": %s}\n' "$(fake_entries_json)"
            ;;
        --list-updates)
            if [[ "${GL_OFFLINE}" == "true" ]]; then
                echo "Internet connection not available" >&2
                return 1
            fi
            if [[ "${GL_JSON}" != "true" ]]; then
                # Before 4.6.0: --json is ignored and a table is printed.
                grep -F -f "${UPDATES}" "${STATE}" 2>/dev/null | tr '|' ' '
                return 0
            fi
            printf '{"schema_version": 1, "updates": %s}\n' "$(fake_entries_json true)"
            ;;
        --integrate)
            [[ -x "$2" ]] || { echo "Error: please specify a valid AppImage file"; return 1; }
            local dest
            dest="${APPIMAGES}/$(printf '%s' "${GL_INTEGRATE_NAME}" | tr 'A-Z ' 'a-z_').appimage"
            cp "$2" "${dest}"
            [[ "${GL_MOVE}" == "true" ]] && rm -f "$2"
            printf '%s|%s|\n' "${GL_INTEGRATE_NAME}" "${dest}" >> "${STATE}"
            echo "${dest} was integrated successfully"
            ;;
        --set-update-source)
            [[ "${GL_SOURCE_STICKS}" == "true" ]] || return 0
            local target="$2" manager_name="$4" tmp="${WORK}/state.tmp" name path manager
            while IFS='|' read -r name path manager; do
                if [[ "${path}" == "${target}" ]]; then manager="${manager_name}"; fi
                printf '%s|%s|%s\n' "${name}" "${path}" "${manager}"
            done < "${STATE}" > "${tmp}"
            mv "${tmp}" "${STATE}"
            ;;
        --update)
            if [[ "${GL_RUNNING}" == "true" ]]; then
                echo "$2 was skipped because the application is running; use --force to skip this check."
                return 0
            fi
            if [[ "${GL_UPDATE_FAILS}" == "true" ]]; then
                echo "Download failed" >&2
                return 1
            fi
            echo "Downloading update from: GithubUpdater"
            echo "$2 updated successfully"
            ;;
    esac
}

define_flatpak() {
    if [[ "${FLATPAK_PRESENT}" != "true" ]]; then
        unset -f flatpak
        return
    fi
    flatpak() {
        printf 'flatpak %s\n' "$*" >> "${CALLS}"
        case "$1" in
            info)
                [[ "$2" == "--${GL_SCOPE}" ]]
                ;;
            run)
                shift 3
                fake_gearlever "$@"
                ;;
            remote-list)
                [[ "${FLATHUB}" == "true" ]] && echo "flathub	Flathub	user"
                return 0
                ;;
            install|update)
                GL_SCOPE="${3#--}"
                return 0
                ;;
            *)
                return 1
                ;;
        esac
    }
}

# expect_rc <want> <got> <what>
expect_rc() {
    if [[ "$2" -eq "$1" ]]; then
        ok "$3: exit $2"
    else
        fail "$3: exit $2, want $1 — log: $(cat "${LOG}")"
    fi
}

# expect_log <fixed-string> <what>
expect_log() {
    if grep -qF -- "$1" "${LOG}"; then
        ok "$2"
    else
        fail "$2 — no '$1' in log: $(cat "${LOG}")"
    fi
}

# expect_call / expect_no_call <ERE> <what>
expect_call() {
    if grep -qE -- "$1" "${CALLS}"; then ok "$2"; else fail "$2 — calls: $(cat "${CALLS}")"; fi
}
expect_no_call() {
    if grep -qE -- "$1" "${CALLS}"; then fail "$2 — calls: $(cat "${CALLS}")"; else ok "$2"; fi
}

# shellcheck source=shell/appimages.sh disable=SC1091
source "${REPO_ROOT}/shell/appimages.sh"

# Core API platform facts read by the sourced installers.
# shellcheck disable=SC2034
WORKBENCH_OS="Linux"
WORKBENCH_ARCH="x86_64"
# shellcheck disable=SC2034
WORKBENCH_DISTRO="rhel"
AUDACITY_PATH="${APPIMAGES}/audacity.appimage"
WANT_SOURCE="gearlever --set-update-source ${AUDACITY_PATH} --manager GithubUpdater repo=audacity/audacity repo_filename=audacity-linux-*-x86_64.AppImage allow_prereleases=false"

# ── Declarations ─────────────────────────────────────────────────────────────
if ! grep -nE '@[A-Z0-9_]+@' "${REPO_ROOT}/shell/appimages.sh" >/dev/null; then
    ok "no unfilled @PLACEHOLDER@ values in shell/appimages.sh"
else
    fail "unfilled placeholder in shell/appimages.sh: $(grep -nE '@[A-Z0-9_]+@' "${REPO_ROOT}/shell/appimages.sh")"
fi

# ── Glob to ERE ──────────────────────────────────────────────────────────────
ere="$(_desktop_glob_to_ere "audacity-linux-*-x86_64.AppImage")"
if printf '%s\n' "https://example.invalid/Audacity-4.0.1/audacity-linux-4.0.1-x86_64.AppImage" | grep -qE "${ere}"; then
    ok "glob→ERE matches the x86_64 asset URL"
else
    fail "glob→ERE (${ere}) didn't match the x86_64 asset URL"
fi
if printf '%s\n' "https://example.invalid/Audacity-4.0.1/audacity-linux-4.0.1-aarch64.AppImage" | grep -qE "${ere}"; then
    fail "glob→ERE (${ere}) matched the aarch64 asset URL"
else
    ok "glob→ERE rejects the aarch64 asset URL"
fi

# ── install-gearlever ────────────────────────────────────────────────────────
reset_state
FLATPAK_PRESENT="false"; GL_SCOPE="none"; define_flatpak
install-gearlever; rc=$?
expect_rc 1 "${rc}" "install-gearlever without flatpak"
expect_log "Run: wb tools install flatpak gearlever" "install-gearlever without flatpak: says to install flatpak first"

reset_state
FLATHUB="false"; GL_SCOPE="none"
install-gearlever; rc=$?
expect_rc 1 "${rc}" "install-gearlever without a Flathub remote"
expect_log "Run: wb tools install flatpak gearlever (install-flatpak adds Flathub)" "install-gearlever without Flathub: says install-flatpak adds it"

reset_state
GL_SCOPE="none"
install-gearlever; rc=$?
expect_rc 0 "${rc}" "install-gearlever (fresh)"
expect_call '^flatpak install -y --user flathub it\.mijorus\.gearlever$' "install-gearlever (fresh): user-scope Flathub install"

reset_state
GL_SCOPE="system"
install-gearlever; rc=$?
expect_rc 0 "${rc}" "install-gearlever (installed system-wide)"
expect_call '^flatpak update -y --system it\.mijorus\.gearlever$' "install-gearlever (installed): updates in the scope it's installed in"
expect_no_call '^flatpak install' "install-gearlever (installed): doesn't install again"

reset_state
GL_JSON="false"
install-gearlever; rc=$?
expect_rc 1 "${rc}" "install-gearlever with a Gear Lever older than 4.6.0"
expect_log "needs Gear Lever 4.6.0 or newer" "Gear Lever without --json: names the version needed"

reset_state
installed-gearlever; rc=$?
expect_rc 0 "${rc}" "installed-gearlever with the user Flatpak"
GL_SCOPE="none"
installed-gearlever; rc=$?
expect_rc 1 "${rc}" "installed-gearlever with no Gear Lever"

# ── An app without Gear Lever ────────────────────────────────────────────────
reset_state
GL_SCOPE="none"
install-audacity; rc=$?
expect_rc 1 "${rc}" "install-audacity without Gear Lever"
expect_log "Run: wb tools install gearlever audacity" "install-audacity without Gear Lever: names the command"
expect_no_call '^(fetch_verified|curl)' "install-audacity without Gear Lever: nothing downloaded"
installed-audacity; rc=$?
expect_rc 1 "${rc}" "installed-audacity without Gear Lever"

reset_state
FLATPAK_PRESENT="false"; GL_SCOPE="none"; define_flatpak
install-audacity; rc=$?
expect_log "Run: wb tools install flatpak gearlever audacity" "install-audacity without flatpak: starts the command with flatpak"

# ── Fresh install from GitHub ────────────────────────────────────────────────
reset_state
TEST_DIGEST=""
install-audacity; rc=$?
expect_rc 1 "${rc}" "install-audacity, no published digest"
expect_no_call '--integrate' "install-audacity, no published digest: nothing integrated"
if [[ -z "$(ls -A "${STAGE_ROOT}" 2>/dev/null)" ]]; then
    ok "install-audacity, no published digest: staging area left empty"
else
    fail "install-audacity, no published digest: staging leftovers: $(ls -A "${STAGE_ROOT}")"
fi

reset_state
installed-audacity; rc=$?
expect_rc 1 "${rc}" "installed-audacity before install"
install-audacity; rc=$?
expect_rc 0 "${rc}" "install-audacity (fresh)"
expect_call '^fetch_verified https://example\.invalid/Audacity-4\.0\.1/audacity-linux-4\.0\.1-x86_64\.AppImage bb$' "install-audacity (fresh): verified download of the x86_64 asset"
if grep -qxF -- "${WANT_SOURCE}" "${CALLS}"; then
    ok "install-audacity (fresh): GitHub update source set on the integrated path"
else
    fail "install-audacity (fresh): expected '${WANT_SOURCE}' — calls: $(cat "${CALLS}")"
fi
if [[ -z "$(ls -A "${STAGE_ROOT}" 2>/dev/null)" ]]; then
    ok "install-audacity (fresh): staging area left empty"
else
    fail "install-audacity (fresh): staging leftovers: $(ls -A "${STAGE_ROOT}")"
fi
expect_log "Audacity installed: ${AUDACITY_PATH}" "install-audacity (fresh): reports the integrated path"
installed-audacity; rc=$?
expect_rc 0 "${rc}" "installed-audacity after install"

reset_state
GL_MOVE="false"
install-audacity >/dev/null 2>&1
if [[ -z "$(ls -A "${STAGE_ROOT}" 2>/dev/null)" ]]; then
    ok "install-audacity with move-on-integration off: staged copy removed"
else
    fail "install-audacity with move-on-integration off: staging leftovers: $(ls -A "${STAGE_ROOT}")"
fi

reset_state
GL_INTEGRATE_NAME="Audacity Nightly"
install-audacity; rc=$?
expect_log 'lists '"${APPIMAGES}"'/audacity_nightly.appimage as "Audacity Nightly", not "Audacity"' "fresh install under another name: warns that installed-* won't find it"

reset_state
GL_SOURCE_STICKS="false"
install-audacity; rc=$?
expect_rc 1 "${rc}" "update source that doesn't take effect"
expect_log "doesn't report GithubUpdater" "update source that doesn't take effect: says so"

# shellcheck disable=SC2034
WORKBENCH_ARCH="aarch64"
reset_state
TEST_DIGEST="aa"
install-audacity; rc=$?
expect_rc 0 "${rc}" "install-audacity (aarch64)"
expect_call '^fetch_verified https://example\.invalid/Audacity-4\.0\.1/audacity-linux-4\.0\.1-aarch64\.AppImage aa$' "install-audacity (aarch64): aarch64 asset"
expect_call 'repo_filename=audacity-linux-\*-aarch64\.AppImage' "install-audacity (aarch64): aarch64 update glob"

reset_state
install-joplin; rc=$?
expect_rc 1 "${rc}" "install-joplin on aarch64"
expect_log "Joplin publishes no aarch64 AppImage" "install-joplin on aarch64: says there's no build"
expect_no_call '^curl' "install-joplin on aarch64: no network call"
# shellcheck disable=SC2034
WORKBENCH_ARCH="x86_64"

reset_state
API_JSON="${API_JOPLIN_TWO}"
GL_INTEGRATE_NAME="Joplin"
install-joplin; rc=$?
expect_rc 1 "${rc}" "glob matching two assets in the release"
expect_log "matches more than one asset" "glob matching two assets: refused, naming both"
expect_no_call '^fetch_verified' "glob matching two assets: nothing downloaded"

# ── Already integrated ───────────────────────────────────────────────────────
reset_state
printf 'Audacity|%s|\n' "${AUDACITY_PATH}" > "${STATE}"
install-audacity; rc=$?
expect_rc 0 "${rc}" "install-audacity (integrated by hand, up to date)"
if grep -qxF -- "${WANT_SOURCE}" "${CALLS}"; then
    ok "integrated by hand: declared update source applied"
else
    fail "integrated by hand: expected '${WANT_SOURCE}' — calls: $(cat "${CALLS}")"
fi
expect_no_call '^fetch_verified' "integrated by hand: nothing downloaded"
expect_no_call '--update ' "integrated by hand, no update: --update not called"
expect_log "Audacity is up to date" "integrated by hand, no update: says up to date"

reset_state
printf 'Audacity|%s|GithubUpdater\n' "${AUDACITY_PATH}" > "${STATE}"
printf '%s\n' "${AUDACITY_PATH}" > "${UPDATES}"
install-audacity; rc=$?
expect_rc 0 "${rc}" "install-audacity (update available)"
expect_call "^gearlever --update ${AUDACITY_PATH} --yes\$" "update available: Gear Lever updates it"

reset_state
printf 'Audacity|%s|GithubUpdater\n' "${AUDACITY_PATH}" > "${STATE}"
printf '%s\n' "${AUDACITY_PATH}" > "${UPDATES}"
GL_RUNNING="true"
install-audacity; rc=$?
expect_rc 1 "${rc}" "update available, app running"
expect_log "Audacity is running, so Gear Lever didn't update it. Close it, then run: wb tools upgrade audacity" "app running: says to close it and re-run"

reset_state
printf 'Audacity|%s|GithubUpdater\n' "${AUDACITY_PATH}" > "${STATE}"
GL_OFFLINE="true"
install-audacity; rc=$?
expect_rc 1 "${rc}" "update check offline"
expect_log "couldn't check for updates" "update check offline: says so rather than 'up to date'"

reset_state
printf 'Audacity|%s|\nAudacity|%s|\n' "${AUDACITY_PATH}" "${APPIMAGES}/audacity_2.appimage" > "${STATE}"
install-audacity 2>/dev/null; rc=$?
expect_rc 1 "${rc}" "two copies integrated"
expect_log "Gear Lever has 2 copies of Audacity integrated" "two copies integrated: refused"
expect_no_call '--set-update-source' "two copies integrated: neither changed"

reset_state
GL_LIST_FAILS="true"
installed-audacity; rc=$?
expect_rc 2 "${rc}" "installed-audacity when Gear Lever doesn't answer (can't tell)"

reset_state
printf 'LM Studio Beta|%s|\n' "${APPIMAGES}/lm_studio_beta.appimage" > "${STATE}"
installed-lmstudio; rc=$?
expect_rc 1 "${rc}" "installed-lmstudio doesn't match 'LM Studio Beta'"

# ── Static URL ───────────────────────────────────────────────────────────────
reset_state
GL_INTEGRATE_NAME="LM Studio"
install-lmstudio; rc=$?
expect_rc 0 "${rc}" "install-lmstudio (fresh, static URL)"
expect_call '^download https://lmstudio\.ai/download/latest/linux/x64\?format=AppImage$' "install-lmstudio: downloads the x64 URL"
expect_log "publishes no checksum" "install-lmstudio: warns the download is checked by HTTPS alone"
expect_call '^gearlever --set-update-source .*/lm_studio\.appimage --manager StaticFileUpdater url=https://lmstudio\.ai/download/latest/linux/x64\?format=AppImage$' "install-lmstudio: static update source set"

# Declarations that must be refused, checked through throwaway installers.
install-test-noverify() { _desktop_appimage_install "name=X" "source=static" "url_x86_64=https://example.invalid/x.AppImage"; }
install-test-http()     { _desktop_appimage_install "name=X" "source=static" "url_x86_64=http://example.invalid/x.AppImage" "verify=none"; }
install-test-badkey()   { _desktop_appimage_install "name=X" "source=github" "repo=a/b" "asset=x"; }
install-test-badsource() { _desktop_appimage_install "name=X" "source=gitlab"; }

reset_state
install-test-noverify; rc=$?
expect_rc 1 "${rc}" "static source without verify=none"
expect_log "source=static needs verify=none" "static source without verify=none: says why"
install-test-http; rc=$?
expect_rc 1 "${rc}" "static http:// URL"
install-test-badkey; rc=$?
expect_rc 1 "${rc}" "unknown declaration key"
expect_log "install-test-badkey: unknown key 'asset'" "unknown declaration key: names it and the installer"
install-test-badsource; rc=$?
expect_rc 1 "${rc}" "unknown source"
expect_no_call '.' "refused declarations: nothing called"

# ── gearlever-update (shell/desktop.sh) ─────────────────────────────────────
# Loaded like a shell would load it: the module's file, with the wrapper that
# runs Gear Lever's Flatpak (this test has no `gearlever` command of its own).
_wb_availability_needs() { :; }
# shellcheck source=shell/desktop.sh disable=SC1091
source "${REPO_ROOT}/shell/desktop.sh"

HAND_ONE="${APPIMAGES}/one.appimage"
HAND_TWO="${APPIMAGES}/two with space.appimage"
HAND_THREE="${APPIMAGES}/three.appimage"
# Apps you integrated yourself: none of them is a workbench tool, and one has
# no update source.
hand_integrated_apps() {
    printf 'One|%s|GithubUpdater\nTwo|%s|StaticFileUpdater\nThree|%s|\n' \
        "${HAND_ONE}" "${HAND_TWO}" "${HAND_THREE}" > "${STATE}"
}

reset_state
hand_integrated_apps
printf '%s\n%s\n' "${HAND_ONE}" "${HAND_TWO}" > "${UPDATES}"
gearlever-update; rc=$?
expect_rc 0 "${rc}" "gearlever-update (two hand-integrated apps have updates)"
expect_call "^gearlever --update ${HAND_ONE} --yes\$" "gearlever-update: updates an app workbench never installed"
expect_call "^gearlever --update ${HAND_TWO} --yes\$" "gearlever-update: a path with a space is passed whole"
expect_no_call "^gearlever --update ${HAND_THREE} " "gearlever-update: leaves alone an app with nothing waiting"
expect_log "2 updated, 0 skipped because they were running, 0 failed" "gearlever-update: summary"

reset_state
hand_integrated_apps
gearlever-update; rc=$?
expect_rc 0 "${rc}" "gearlever-update (nothing waiting)"
expect_no_call '^gearlever --update ' "gearlever-update, nothing waiting: --update not called"
expect_log "every app Gear Lever manages is up to date" "gearlever-update, nothing waiting: says up to date"

reset_state
hand_integrated_apps
printf '%s\n' "${HAND_ONE}" > "${UPDATES}"
GL_RUNNING="true"
gearlever-update; rc=$?
expect_rc 1 "${rc}" "gearlever-update (app running)"
expect_log "${HAND_ONE} is running, so Gear Lever didn't update it" "gearlever-update, app running: says so"
expect_log "0 updated, 1 skipped" "gearlever-update, app running: counted as skipped"

reset_state
hand_integrated_apps
printf '%s\n' "${HAND_ONE}" > "${UPDATES}"
GL_UPDATE_FAILS="true"
gearlever-update; rc=$?
expect_rc 1 "${rc}" "gearlever-update (an update fails)"
expect_log "updating ${HAND_ONE} failed: Download failed" "gearlever-update, failed update: says why"

reset_state
hand_integrated_apps
printf '%s\n' "${HAND_ONE}" > "${UPDATES}"
GL_OFFLINE="true"
gearlever-update; rc=$?
expect_rc 1 "${rc}" "gearlever-update (offline)"
expect_log "couldn't list its updates" "gearlever-update, offline: says so rather than 'up to date'"
expect_no_call '^gearlever --update ' "gearlever-update, offline: nothing updated"

reset_state
hand_integrated_apps
GL_JSON="false"
gearlever-update; rc=$?
expect_rc 1 "${rc}" "gearlever-update (Gear Lever older than 4.6.0)"
expect_no_call '^gearlever --update ' "gearlever-update, old Gear Lever: nothing updated"

reset_state
GL_SCOPE="none"
gearlever-update 2>"${WORK}/err"; rc=$?
expect_rc 127 "${rc}" "gearlever-update (Gear Lever not installed)"
if grep -qF "wb tools install gearlever" "${WORK}/err"; then
    ok "gearlever-update, not installed: says how to install it"
else
    fail "gearlever-update, not installed: stderr was '$(cat "${WORK}/err")'"
fi
gearlever-update --if-installed 2>"${WORK}/err"; rc=$?
expect_rc 0 "${rc}" "gearlever-update --if-installed (Gear Lever not installed)"
if [[ ! -s "${WORK}/err" ]]; then
    ok "gearlever-update --if-installed, not installed: silent"
else
    fail "gearlever-update --if-installed, not installed: stderr was '$(cat "${WORK}/err")'"
fi
expect_no_call '^gearlever' "gearlever-update, not installed: Gear Lever never run"

reset_state
gearlever-update --bogus 2>/dev/null; rc=$?
expect_rc 2 "${rc}" "gearlever-update --bogus"
gearlever-update --help >/dev/null; rc=$?
expect_rc 0 "${rc}" "gearlever-update --help"
expect_no_call '.' "gearlever-update, bad option and --help: nothing called"

# ── gearlever wrapper (shell/desktop.sh) ─────────────────────────────────────
for sh in bash zsh; do
    if ! command -v "${sh}" >/dev/null 2>&1; then
        echo "SKIP: ${sh} not installed"
        continue
    fi
    out="$(HOME="${HOME}" "${sh}" -c "_wb_availability_needs() { :; }; source '${REPO_ROOT}/shell/desktop.sh'; typeset -f gearlever >/dev/null && echo defined || echo absent" 2>&1)"
    if [[ "${out}" == "defined" ]]; then
        ok "${sh}: gearlever wrapper defined when nothing else is called gearlever"
    else
        fail "${sh}: gearlever wrapper: '${out}'"
    fi
    out="$(HOME="${HOME}" "${sh}" -c "_wb_availability_needs() { :; }; gearlever() { echo mine; }; source '${REPO_ROOT}/shell/desktop.sh'; gearlever" 2>&1)"
    if [[ "${out}" == "mine" ]]; then
        ok "${sh}: an existing gearlever function is left alone"
    else
        fail "${sh}: existing gearlever function replaced: '${out}'"
    fi
    out="$(HOME="${HOME}" PATH="/usr/bin:/bin" "${sh}" -c "_wb_availability_needs() { :; }; source '${REPO_ROOT}/shell/desktop.sh'; gearlever --list-installed; echo rc=\$?" 2>&1)"
    if [[ "${out}" == *"wb tools install gearlever"*"rc=127" ]]; then
        ok "${sh}: wrapper without Gear Lever says how to install it"
    else
        fail "${sh}: wrapper without Gear Lever: '${out}'"
    fi
done

echo
if [[ "${FAILED}" -gt 0 ]]; then
    echo "${FAILED} of ${check_no} checks failed"
    exit 1
fi
echo "All ${check_no} checks passed"
