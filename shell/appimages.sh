#!/usr/bin/env bash
# shell/appimages.sh — workbench-desktop
# install-gearlever, and the AppImages Gear Lever manages for workbench
# (install-audacity, install-joplin, install-internxt, install-lmstudio,
# install-bionic), with
# their installed-* predicates (workbench-core docs/decisions-log.md D146).
#
# Gear Lever (it.mijorus.gearlever) owns each AppImage once it's installed:
# its desktop entry, icon, file under ~/AppImages, and its updates. This file
# only drives Gear Lever's CLI, so an app installed here is the same as one
# integrated by hand. It updates from the Gear Lever window,
# `gearlever --update --all`, or `wb tools upgrade <app>`.
#
# One `wb tools install <app>` downloads the current AppImage (SHA-256
# verified when upstream publishes one), integrates it with Gear Lever, and
# sets its update source. Run again, or as `wb tools upgrade <app>`, it
# re-applies the declared update source and lets Gear Lever update the app
# when there's a newer release.
#
# Gear Lever behaviour this file relies on, read from its 4.6.2 source
# (src/Cli.py, src/main.py, src/providers/AppImageProvider.py,
# src/models/*Updater.py):
#   - --list-installed --json and --list-updates --json print one JSON
#     document, {"schema_version": 1, ...}, holding flat per-app objects
#     written with json.dumps' default ", " and ": " separators. Added in
#     4.6.0, the oldest Gear Lever this file accepts.
#   - --set-update-source <file> --manager <M> key=value... needs exactly the
#     manager's keys, and replaces any earlier config for that file. Gear
#     Lever keys the config by the integrated file's path, so this runs
#     after --integrate.
#   - --integrate <file> --yes copies the AppImage into Gear Lever's folder
#     and deletes the original only when "move on integration" is on (the
#     default). The staged download is removed here either way.
#   - --update <file> --yes downloads even without a newer release, and
#     skips a running app with exit status 0.
#   - --list-updates exits 1 when its connection check fails.
# Why the CLI and not gearlever.conf: each app's config section is named by
# md5(<integrated path>), and Gear Lever picks that path during
# integration. The CLI validates the config and writes the right section.
#
# Installers run under bash only (wb tools), never in an interactive zsh.

_DESKTOP_GEARLEVER_ID="it.mijorus.gearlever"

# ── Gear Lever ────────────────────────────────────────────────────────────────

# _desktop_gearlever_route
# Prints how Gear Lever is installed: flatpak-user, flatpak-system, or
# native:<path> (a gearlever executable on PATH, e.g. from the AUR). Returns
# 1, printing nothing, when it isn't installed. type -P skips the
# `alias gearlever=...` upstream suggests: aliases don't apply here.
_desktop_gearlever_route() {
    local native_bin
    if command -v flatpak >/dev/null 2>&1; then
        if flatpak info --user "${_DESKTOP_GEARLEVER_ID}" >/dev/null 2>&1; then
            echo "flatpak-user"
            return 0
        fi
        if flatpak info --system "${_DESKTOP_GEARLEVER_ID}" >/dev/null 2>&1; then
            echo "flatpak-system"
            return 0
        fi
    fi
    native_bin="$(type -P gearlever 2>/dev/null)"
    if [[ -n "${native_bin}" ]]; then
        echo "native:${native_bin}"
        return 0
    fi
    return 1
}

# _desktop_gearlever <args...>
# Runs the Gear Lever CLI through whichever route is installed.
_desktop_gearlever() {
    local route
    route="$(_desktop_gearlever_route)" || return 127
    case "${route}" in
        flatpak-user)   flatpak run --user "${_DESKTOP_GEARLEVER_ID}" "$@" ;;
        flatpak-system) flatpak run --system "${_DESKTOP_GEARLEVER_ID}" "$@" ;;
        native:*)       "${route#native:}" "$@" ;;
    esac
}

# _desktop_flathub_configured — 0 when a flathub remote exists in either
# scope (the same check install-flatpak makes before adding one).
_desktop_flathub_configured() {
    flatpak remote-list --user 2>/dev/null | grep -q 'flathub' && return 0
    flatpak remote-list --system 2>/dev/null | grep -q 'flathub'
}

# _desktop_gearlever_setup_cmd [tool]
# The wb command that gets Gear Lever installed, then [tool]. It starts
# with flatpak when flatpak or its Flathub remote is missing:
# install-flatpak installs flatpak and adds Flathub, and does nothing it
# doesn't need to.
_desktop_gearlever_setup_cmd() {
    local cmd="wb tools install"
    if ! command -v flatpak >/dev/null 2>&1 || ! _desktop_flathub_configured; then
        cmd="${cmd} flatpak"
    fi
    cmd="${cmd} gearlever"
    [[ -n "${1:-}" ]] && cmd="${cmd} $1"
    printf '%s\n' "${cmd}"
}

# _desktop_gl_list <installed|updates>
# Prints one line per app, Gear Lever's JSON object for it, from
# `--list-<installed|updates> --json`. Returns 1, printing nothing, when the
# command fails or doesn't print a schema_version 1 document: Gear Lever
# older than 4.6.0, or --list-updates without a connection.
# The per-app objects hold no nested objects, so '{"name": [^{}]*}' matches
# exactly one each. A name or path containing { or } isn't supported.
_desktop_gl_list() {
    local doc
    doc="$(_desktop_gearlever "--list-$1" --json 2>/dev/null)" || return 1
    case "${doc}" in
        '{"schema_version": 1,'*) ;;
        *) return 1 ;;
    esac
    printf '%s\n' "${doc}" | grep -o '{"name": [^{}]*}'
    return 0
}

# _desktop_gl_field <field>
# Reads _desktop_gl_list lines on stdin and prints the string value of
# <field> from each. A null value prints nothing.
_desktop_gl_field() {
    sed -n "s/.*\"$1\": \"\([^\"]*\)\".*/\1/p"
}

# _desktop_gearlever_check_version
# Fails, with the fix, when Gear Lever is older than 4.6.0 (no --json).
_desktop_gearlever_check_version() {
    local route
    route="$(_desktop_gearlever_route)" || return 1
    if _desktop_gl_list installed >/dev/null; then
        return 0
    fi
    case "${route}" in
        native:*)
            log_error "Gear Lever at ${route#native:} gave no JSON app list — workbench needs Gear Lever 4.6.0 or newer. Update it with the package manager that installed it."
            ;;
        *)
            log_error "Gear Lever gave no JSON app list — workbench needs Gear Lever 4.6.0 or newer. Run: wb tools upgrade gearlever"
            ;;
    esac
    return 1
}

install-gearlever() {
    local route scope
    if [[ "${WORKBENCH_OS:-}" != "Linux" ]]; then
        log_error "Gear Lever manages Linux AppImages, so it's Linux-only"
        return 1
    fi

    # Installed already: update the Flatpak, or leave a native install to
    # the package manager that owns it.
    route="$(_desktop_gearlever_route)"
    case "${route}" in
        flatpak-user|flatpak-system)
            scope="${route#flatpak-}"
            log_info "Updating Gear Lever (Flathub, ${scope} install)..."
            if ! flatpak update -y "--${scope}" "${_DESKTOP_GEARLEVER_ID}"; then
                log_error "Gear Lever: flatpak update failed"
                return 1
            fi
            _desktop_gearlever_check_version
            return
            ;;
        native:*)
            log_info "Gear Lever is installed outside Flatpak (${route#native:}) — update it with the package manager that installed it"
            _desktop_gearlever_check_version
            return
            ;;
    esac

    # Flathub is Gear Lever's only upstream distribution. Without flatpak
    # or the Flathub remote, say which wb command sets them up rather than
    # installing flatpak from here: that's a system package, and its own
    # installer explains what it changes.
    if ! command -v flatpak >/dev/null 2>&1; then
        log_error "Gear Lever installs from Flathub, and flatpak isn't installed. Run: $(_desktop_gearlever_setup_cmd)"
        return 1
    fi
    if ! _desktop_flathub_configured; then
        log_error "Gear Lever installs from Flathub, and no Flathub remote is set up. Run: $(_desktop_gearlever_setup_cmd) (install-flatpak adds Flathub)"
        return 1
    fi

    # Same explicit-scope order as install-opendeck: user, then system. An
    # unscoped install is ambiguous when Flathub is configured in both.
    log_info "Installing Gear Lever from Flathub..."
    if ! flatpak install -y --user flathub "${_DESKTOP_GEARLEVER_ID}" 2>/dev/null; then
        if ! flatpak install -y --system flathub "${_DESKTOP_GEARLEVER_ID}"; then
            log_error "Gear Lever: Flathub install failed (tried --user, then --system)"
            return 1
        fi
    fi
    _desktop_gearlever_check_version || return 1
    log_info "Gear Lever installed. Install AppImages with it: wb tools install <app> (wb tools list shows them)"
}

installed-gearlever() {
    _desktop_gearlever_route >/dev/null
}

# ── AppImages ─────────────────────────────────────────────────────────────────

# _desktop_glob_to_ere <glob>
# Converts a release asset glob (Gear Lever matches it with Python's
# fnmatch: * and ?) into an ERE for the last segment of a download URL, so
# one declaration drives both the first download here and Gear Lever's
# updates. [ ] are matched literally, not as fnmatch character classes.
_desktop_glob_to_ere() {
    local ere
    ere="$(printf '%s' "$1" \
        | sed -e 's/[][\.^$+(){}|]/\\&/g' \
              -e 's/\*/[^\/]*/g' \
              -e 's/?/[^\/]/g')"
    printf '/%s$\n' "${ere}"
}

# _desktop_appimage_paths <name>
# Paths of the integrated AppImages Gear Lever lists under <name>, one per
# line. Returns 1 when Gear Lever can't be asked.
_desktop_appimage_paths() {
    local entries
    entries="$(_desktop_gl_list installed)" || return 1
    [[ -z "${entries}" ]] && return 0
    printf '%s\n' "${entries}" | grep -F "\"name\": \"$1\", " | _desktop_gl_field path
    return 0
}

# _desktop_appimage_installed <name>
# The installed-<app> contract: 0 integrated, 1 not (including no Gear
# Lever), 2 can't tell (Gear Lever didn't answer).
_desktop_appimage_installed() {
    local paths
    _desktop_gearlever_route >/dev/null || return 1
    paths="$(_desktop_appimage_paths "$1")" || return 2
    [[ -n "${paths}" ]]
}

# _desktop_appimage_install key=value...
#
# Declares one AppImage and installs or updates it. Keys:
#   name=<Name>           the name Gear Lever lists the app under
#                         (gearlever --list-installed). Required.
#   source=github|static  where the AppImage and its updates come from.
#
#   source=github:
#     repo=<owner/repo>       GitHub repository publishing release assets.
#     asset_x86_64=<glob>     release asset name for each architecture, as
#     asset_aarch64=<glob>    a Gear Lever glob (* and ?). Must match one
#                             asset per release.
#     prereleases=true|false  track pre-releases too (default false).
#   source=static:
#     url_x86_64=<https-url>  a URL that always serves the latest AppImage,
#     url_aarch64=<https-url> per architecture.
#     verify=none             required: static URLs publish no checksum, so
#                             the declaration says the download is checked
#                             by HTTPS alone (D146).
#
# An architecture with no asset_/url_ key isn't offered for that app.
_desktop_appimage_install() {
    local tool="${FUNCNAME[1]#install-}"
    local arg key value
    local name="" source="" repo="" prereleases="false" verify=""
    local asset_x86_64="" asset_aarch64="" url_x86_64="" url_aarch64=""
    local arch asset url paths count

    for arg in "$@"; do
        key="${arg%%=*}"
        value="${arg#*=}"
        case "${key}" in
            name)          name="${value}" ;;
            source)        source="${value}" ;;
            repo)          repo="${value}" ;;
            prereleases)   prereleases="${value}" ;;
            asset_x86_64)  asset_x86_64="${value}" ;;
            asset_aarch64) asset_aarch64="${value}" ;;
            url_x86_64)    url_x86_64="${value}" ;;
            url_aarch64)   url_aarch64="${value}" ;;
            verify)        verify="${value}" ;;
            *)
                log_error "install-${tool}: unknown key '${key}'"
                return 1
                ;;
        esac
    done

    # ── The declaration itself ──
    if [[ -z "${name}" ]]; then
        log_error "install-${tool}: name= is required"
        return 1
    fi
    case "${prereleases}" in
        true|false) ;;
        *) log_error "install-${tool}: prereleases= must be true or false"; return 1 ;;
    esac

    if [[ "${WORKBENCH_OS:-}" != "Linux" ]]; then
        log_error "${name}: AppImages are Linux-only"
        return 1
    fi
    case "${WORKBENCH_ARCH:-}" in
        x86_64|amd64)  arch="x86_64";  asset="${asset_x86_64}";  url="${url_x86_64}" ;;
        aarch64|arm64) arch="aarch64"; asset="${asset_aarch64}"; url="${url_aarch64}" ;;
        *)
            log_error "${name}: unsupported architecture ${WORKBENCH_ARCH:-unknown}"
            return 1
            ;;
    esac

    case "${source}" in
        github)
            if [[ -z "${repo}" ]]; then
                log_error "install-${tool}: source=github needs repo="
                return 1
            fi
            if [[ -z "${asset}" ]]; then
                log_error "${name} publishes no ${arch} AppImage"
                return 1
            fi
            ;;
        static)
            if [[ -z "${url}" ]]; then
                log_error "${name} publishes no ${arch} AppImage"
                return 1
            fi
            if [[ "${url}" != https://* ]]; then
                log_error "install-${tool}: url_${arch}= must be an https:// URL"
                return 1
            fi
            if [[ "${verify}" != "none" ]]; then
                log_error "install-${tool}: source=static needs verify=none — the URL publishes no checksum, so the declaration must say so"
                return 1
            fi
            ;;
        *)
            log_error "install-${tool}: source= must be github or static"
            return 1
            ;;
    esac

    # ── Gear Lever ──
    if ! _desktop_gearlever_route >/dev/null; then
        log_error "${name} installs through Gear Lever, which isn't installed. Run: $(_desktop_gearlever_setup_cmd "${tool}")"
        return 1
    fi
    _desktop_gearlever_check_version || return 1

    paths="$(_desktop_appimage_paths "${name}")" || {
        log_error "${name}: couldn't read Gear Lever's app list"
        return 1
    }
    count="$(printf '%s' "${paths}" | grep -c '^')"

    if [[ "${count}" -gt 1 ]]; then
        log_error "Gear Lever has ${count} copies of ${name} integrated — remove the ones you don't want in Gear Lever, then run this again:"
        printf '%s\n' "${paths}" | sed 's/^/  /' >&2
        return 1
    fi

    # ── Already integrated: converge the update source, then update ──
    if [[ "${count}" -eq 1 ]]; then
        _desktop_appimage_set_source "${paths}" "${source}" "${repo}" "${asset}" "${prereleases}" "${url}" \
            || return 1
        _desktop_appimage_update "${name}" "${paths}" "${tool}"
        return
    fi

    # ── Fresh install ──
    _desktop_appimage_fresh_install "${name}" "${tool}" "${source}" "${repo}" "${asset}" "${prereleases}" "${url}"
}

# _desktop_appimage_set_source <path> <source> <repo> <asset> <prereleases> <url>
# Sets the app's Gear Lever update source from the declaration, then checks
# Gear Lever reports that manager for it. The keys are exactly the ones each
# manager's get_config_from_form returns, which --set-update-source
# requires.
_desktop_appimage_set_source() {
    local app_path="$1" source="$2" repo="$3" asset="$4" prereleases="$5" url="$6"
    local manager described rc

    case "${source}" in
        github)
            manager="GithubUpdater"
            described="github.com/${repo} (${asset})"
            _desktop_gearlever --set-update-source "${app_path}" --manager "${manager}" \
                "repo=${repo}" \
                "repo_filename=${asset}" \
                "allow_prereleases=${prereleases}" >/dev/null 2>&1
            rc=$?
            ;;
        static)
            manager="StaticFileUpdater"
            described="${url}"
            _desktop_gearlever --set-update-source "${app_path}" --manager "${manager}" \
                "url=${url}" >/dev/null 2>&1
            rc=$?
            ;;
    esac
    if [[ "${rc}" -ne 0 ]]; then
        log_error "Gear Lever refused the update source for ${app_path}"
        return 1
    fi

    if ! _desktop_gl_list installed \
            | grep -F "\"path\": \"${app_path}\", " \
            | grep -qF "\"manager\": \"${manager}\""; then
        log_error "Gear Lever doesn't report ${manager} for ${app_path} after setting it"
        return 1
    fi
    log_info "Updates: ${described}, through Gear Lever"
}

# _desktop_appimage_update <name> <path> <tool>
# Updates through Gear Lever when it reports a newer release. --update on
# its own would download every time, so --list-updates decides first.
_desktop_appimage_update() {
    local name="$1" app_path="$2" tool="$3"
    local updates update_paths out rc

    if ! updates="$(_desktop_gl_list updates)"; then
        log_error "${name}: Gear Lever couldn't check for updates (it found no internet connection). Try again: wb tools upgrade ${tool}"
        return 1
    fi
    update_paths="$(_desktop_gl_field path <<< "${updates}")"
    if ! grep -qxF "${app_path}" <<< "${update_paths}"; then
        log_info "${name} is up to date (${app_path})"
        return 0
    fi

    log_info "Updating ${name} with Gear Lever..."
    out="$(_desktop_gearlever --update "${app_path}" --yes 2>&1)"
    rc=$?
    case "${out}" in
        *"was skipped because the application is running"*)
            log_warn "${name} is running, so Gear Lever didn't update it. Close it, then run: wb tools upgrade ${tool}"
            return 1
            ;;
    esac
    if [[ "${rc}" -ne 0 ]]; then
        log_error "${name}: Gear Lever's update failed: ${out##*$'\n'}"
        return 1
    fi
    log_info "${name} updated (${app_path})"
}

# _desktop_appimage_fetch_github <repo> <asset-glob> <prereleases> <dest-dir>
# Downloads the newest release asset matching the glob into <dest-dir>,
# verified against GitHub's published SHA-256, and prints its path.
_desktop_appimage_fetch_github() {
    local repo="$1" glob="$2" prereleases="$3" dest_dir="$4"
    local api_url api_response asset_ere url other digest

    # Gear Lever reads /releases/latest unless pre-releases are allowed; then
    # it walks the release list newest first and takes the first release
    # with a matching asset. Do the same, so the first install and later
    # updates pick the same file.
    api_url="https://api.github.com/repos/${repo}/releases/latest"
    if [[ "${prereleases}" == "true" ]]; then
        api_url="https://api.github.com/repos/${repo}/releases?per_page=20"
    fi
    if ! api_response="$(curl -fsS "${api_url}")"; then
        log_error "Couldn't query ${repo}'s releases (curl failed — network, TLS, or a non-2xx response such as GitHub's rate limit)"
        return 1
    fi

    asset_ere="$(_desktop_glob_to_ere "${glob}")"
    url="$(_wb_gh_release_asset_url "${api_response}" "${asset_ere}")"
    if [[ -z "${url}" ]]; then
        log_error "No release asset in ${repo} matches ${glob}"
        return 1
    fi

    # One release: a glob matching two of its assets would install whichever
    # GitHub lists first (Joplin-*.AppImage would also match a future
    # Joplin-<version>-arm64.AppImage). Refuse, naming both. Skipped with
    # pre-releases, where older releases match the glob too.
    if [[ "${prereleases}" != "true" ]]; then
        other="$(_wb_gh_release_asset_url "${api_response//${url}/}" "${asset_ere}")"
        if [[ -n "${other}" ]]; then
            log_error "${glob} matches more than one asset in ${repo}'s latest release (${url##*/}, ${other##*/}) — make the declaration's glob match one"
            return 1
        fi
    fi

    digest="$(_wb_gh_asset_digest "${api_response}" "${url}")"
    if [[ -z "${digest}" ]]; then
        log_error "No published SHA-256 for ${url##*/} — refusing to install it"
        return 1
    fi
    # stdout is this function's answer (the path); anything else goes to stderr.
    _wb_fetch_verified "${url}" "${dest_dir}/${url##*/}" "${digest}" >&2 || return 1
    printf '%s\n' "${dest_dir}/${url##*/}"
}

# _desktop_appimage_fetch_static <url> <dest-dir> <tool>
# Downloads <url> (https only, redirects included) into <dest-dir> and
# prints its path. The declaration said verify=none; say so every time.
_desktop_appimage_fetch_static() {
    local url="$1" dest_dir="$2" tool="$3"
    log_warn "${url} publishes no checksum — this download is checked by HTTPS alone"
    _download_file_robust "${url}" "${dest_dir}/${tool}.AppImage" >&2 || return 1
    printf '%s\n' "${dest_dir}/${tool}.AppImage"
}

# _desktop_appimage_fuse_hint <name>
# Most AppImages need FUSE 2 (libfuse.so.2) to start. Warn, with the
# package, when ldconfig can't find it; install nothing.
_desktop_appimage_fuse_hint() {
    local name="$1" ldconfig_bin pkg
    ldconfig_bin="$(PATH="${PATH}:/usr/sbin:/sbin" command -v ldconfig 2>/dev/null)"
    [[ -z "${ldconfig_bin}" ]] && return 0
    "${ldconfig_bin}" -p 2>/dev/null | grep -q 'libfuse\.so\.2' && return 0

    case "${WORKBENCH_DISTRO:-}" in
        rhel)   pkg="fuse-libs" ;;
        debian) pkg="libfuse2 (libfuse2t64 on Ubuntu 24.04 and later)" ;;
        arch)   pkg="fuse2" ;;
        suse)   pkg="libfuse2" ;;
        *)      pkg="your distribution's FUSE 2 library" ;;
    esac
    log_warn "${name}: FUSE 2 (libfuse.so.2) isn't installed, and most AppImages need it to start. If ${name} doesn't open, install ${pkg}."
}

# _desktop_appimage_fresh_install <name> <tool> <source> <repo> <asset> <prereleases> <url>
_desktop_appimage_fresh_install() {
    local name="$1" tool="$2" source="$3" repo="$4" asset="$5" prereleases="$6" url="$7"
    local stage_root stage_dir staged before out new_paths new_path listed_name

    # Stage under $HOME, not $TMPDIR: Gear Lever's Flatpak sees the host
    # filesystem, and a cache dir is somewhere both are sure to agree on.
    stage_root="${XDG_CACHE_HOME:-${HOME}/.cache}/workbench/appimages"
    if ! mkdir -p "${stage_root}"; then
        log_error "Can't create ${stage_root}"
        return 1
    fi
    if ! stage_dir="$(mktemp -d "${stage_root}/stage.XXXXXX")"; then
        log_error "mktemp failed under ${stage_root}"
        return 1
    fi

    log_info "Downloading ${name}..."
    case "${source}" in
        github) staged="$(_desktop_appimage_fetch_github "${repo}" "${asset}" "${prereleases}" "${stage_dir}")" ;;
        static) staged="$(_desktop_appimage_fetch_static "${url}" "${stage_dir}" "${tool}")" ;;
    esac
    if [[ -z "${staged}" || ! -f "${staged}" ]]; then
        rm -rf "${stage_dir}"
        return 1
    fi
    chmod 0755 "${staged}"

    # Gear Lever chooses the integrated path (from the desktop entry's Name,
    # with a suffix on a clash); find it as the one path that's new.
    before="$(_desktop_gl_list installed | _desktop_gl_field path)"
    log_info "Integrating ${name} with Gear Lever..."
    if ! out="$(_desktop_gearlever --integrate "${staged}" --yes 2>&1)"; then
        log_error "Gear Lever couldn't integrate ${staged##*/}: ${out##*$'\n'}"
        rm -rf "${stage_dir}"
        return 1
    fi
    # Gear Lever copied the file into its own folder; any staged copy left
    # behind ("move on integration" off) is a duplicate.
    rm -rf "${stage_dir}"

    new_paths="$(_desktop_gl_list installed | _desktop_gl_field path \
        | grep -vxF -f <(printf '%s\n' "${before}"))"
    if [[ "$(printf '%s' "${new_paths}" | grep -c '^')" -ne 1 ]]; then
        log_error "Integrated ${staged##*/}, but couldn't find which app Gear Lever added — check gearlever --list-installed"
        return 1
    fi
    new_path="${new_paths}"

    listed_name="$(_desktop_gl_list installed \
        | grep -F "\"path\": \"${new_path}\", " \
        | _desktop_gl_field name)"
    if [[ "${listed_name}" != "${name}" ]]; then
        log_warn "Gear Lever lists ${new_path} as \"${listed_name}\", not \"${name}\" — installed-${tool} won't find it until install-${tool} declares name=${listed_name}"
    fi

    _desktop_appimage_set_source "${new_path}" "${source}" "${repo}" "${asset}" "${prereleases}" "${url}" \
        || return 1
    _desktop_appimage_fuse_hint "${name}"
    log_info "${name} installed: ${new_path}"
}

# ── Declared AppImages ────────────────────────────────────────────────────────
# One install-<app>/installed-<app> pair per app. wb tools finds installers by
# reading these definitions from the file, so each app needs both written
# out; the facts live in the key=value arguments. name= is what
# `gearlever --list-installed` shows for the app.

install-audacity() {
    _desktop_appimage_install \
        "name=Audacity" \
        "source=github" \
        "repo=audacity/audacity" \
        "asset_x86_64=audacity-linux-*-x86_64.AppImage" \
        "asset_aarch64=audacity-linux-*-aarch64.AppImage"
}
installed-audacity() {
    _desktop_appimage_installed "Audacity"
}

# Joplin publishes an x86_64 AppImage only (Joplin-<version>.AppImage).
install-joplin() {
    _desktop_appimage_install \
        "name=Joplin" \
        "source=github" \
        "repo=laurent22/joplin" \
        "asset_x86_64=Joplin-*.AppImage"
}
installed-joplin() {
    _desktop_appimage_installed "Joplin"
}

# Internxt Drive publishes an x86_64 AppImage only (Internxt-<version>.AppImage).
install-internxt() {
    _desktop_appimage_install \
        "name=Internxt" \
        "source=github" \
        "repo=internxt/drive-desktop-linux" \
        "asset_x86_64=Internxt-*.AppImage"
}
installed-internxt() {
    _desktop_appimage_installed "Internxt"
}

# LM Studio's download URLs redirect to the current versioned AppImage on
# installers.lmstudio.ai. Gear Lever's static updater compares the size the
# URL reports with the installed file's size.
install-lmstudio() {
    _desktop_appimage_install \
        "name=LM Studio" \
        "source=static" \
        "url_x86_64=https://lmstudio.ai/download/latest/linux/x64?format=AppImage" \
        "url_aarch64=https://lmstudio.ai/download/latest/linux/arm64?format=AppImage" \
        "verify=none"
}
installed-lmstudio() {
    _desktop_appimage_installed "LM Studio"
}

# Bionic, LM Studio's agent app. Same latest-release URL scheme as LM
# Studio, under /download/bionic/.
install-bionic() {
    _desktop_appimage_install \
        "name=Bionic" \
        "source=static" \
        "url_x86_64=https://lmstudio.ai/download/bionic/latest/linux/x64" \
        "url_aarch64=https://lmstudio.ai/download/bionic/latest/linux/arm64" \
        "verify=none"
}
installed-bionic() {
    _desktop_appimage_installed "Bionic"
}
