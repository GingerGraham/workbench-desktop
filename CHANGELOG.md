# Changelog

All notable changes to `workbench-desktop` are documented here.

## [Unreleased]

## [0.6.1] - 2026-12-16

### Fixed

- Re-running an AppImage installer, or `wb tools upgrade` on one, could now and
  then say the app was up to date when Gear Lever had an update waiting,
  skipping it until the next run. How often depended on timing. The check now
  reads Gear Lever's whole update list before looking for the app.

## [0.6.0] - 2026-12-14

### Added

- **`gearlever-update`.** Updates every app Gear Lever manages that has an
  update waiting, including AppImages you integrated yourself that workbench
  has no installer for. It asks Gear Lever for its update list first, so it
  never downloads an app that is already current, and it leaves a running app
  for next time. `--if-installed` exits quietly when Gear Lever is not
  installed. With workbench-distro, `distro-update` runs it after Flatpak.

## [0.5.2] - 2026-12-10

### Fixed

- Opening a shell no longer makes the distro offer to install `flatpak` when
  it isn't installed (Fedora's PackageKit prompt). The `gearlever` check that
  the desktop functions run at shell start now looks for `flatpak` first.

## [0.5.1] - 2026-12-08

### Changed

- Updating documentation

## [0.5.0] - 2026-12-07

### Added

- **AppImages through Gear Lever, with updates set up in one command
  (workbench-core D146).** `wb tools install gearlever` installs Gear Lever
  from Flathub; without flatpak or Flathub it says to run
  `wb tools install flatpak gearlever`. `wb tools install audacity`,
  `joplin`, `internxt`, `lmstudio` and `bionic` each download the current
  AppImage (SHA-256 checked against GitHub's published digest for
  Audacity, Joplin and Internxt; HTTPS only for LM Studio and Bionic, which
  publish no checksum), integrate it with Gear Lever, and set its update
  source: GitHub releases for Audacity, Joplin and Internxt, lmstudio.ai's
  latest-release URL for LM Studio and Bionic. Run again, or through
  `wb tools upgrade`, they re-apply that source, so an app integrated by
  hand picks it up, and update only when Gear Lever reports a newer
  release. A `gearlever` command runs the Flatpak's CLI unless you already
  have one.

### Changed

- **Bug report template asks for OS family and environment separately.**
  The single "Platform" dropdown is replaced by an "Operating system"
  dropdown (Fedora/RHEL, Debian/Ubuntu, Arch, SUSE, other Linux, macOS),
  an optional distribution and version field, and an "Environment"
  dropdown (directly on the OS, container, or WSL2), so a report says
  which distro it ran on and whether that was WSL2 or a container.
- **Agent and contributor guidance covers the stale-base CHANGELOG trap
  (workbench-core D115).** `AGENTS.md`, `.github/copilot-instructions.md`,
  `CONTRIBUTING.md`, the PR template and the conventional-commits skill
  checklist now say to check, before opening a PR and before any later
  push, that a release which landed on `main` since you branched hasn't
  left your `[Unreleased]` entry inside the released section, and to look
  at the Release run after merging.

## [0.4.0] - 2026-10-27

### Fixed

- **`wb tools install opendeck` installs this machine's architecture.** It
  took the first `.rpm`/`.deb` in the release, and OpenDeck now publishes
  both x86_64 and aarch64 packages, so an x86_64 host could be handed the
  aarch64 one. It now matches `amd64`/`x86_64` or `arm64`/`aarch64`.
- **`get-desktop-functions` lists the module's names in zsh.** The
  hand-written getter used `BASH_SOURCE` inside a function, which zsh
  doesn't set, so in zsh it printed `(none)`. It's gone; workbench-core
  now generates the getter from the manifest (its `docs/decisions-log.md`
  D89). Its header reads `Desktop-app release listing helpers —
  functions:`, and `get-desktop-functions` no longer lists itself.
- **README no longer points at the removed `wb tools update`.** It says
  `wb tools install <name>` / `wb tools upgrade <name>`.
- **`list-opendeck-releases` / `list-noteshub-releases` report a failed
  request.** They use `curl -fsS`, so an HTTP error (a GitHub rate limit,
  say) prints curl's error instead of an empty list.

### Added

- **`wb tools` can tell whether OpenDeck is installed.** New
  `installed-opendeck` is true when the Flatpak `me.amankhanna.opendeck`
  is installed (user or system) or the `opendeck` binary is on `PATH`
  (the release RPM/DEB installs it), so `wb tools upgrade opendeck`
  works. New `installed-noteshub` checks the `NotesHub` RPM or `noteshub`
  DEB package, names read from the packages' own metadata.

### Removed

- **`install-opendeck-version` and `install-noteshub-version`.** They
  were never implemented and always failed. Installers take no arguments
  (workbench-core `docs/decisions-log.md` D102). Use
  `wb tools install opendeck` / `wb tools install noteshub` for the
  latest release.

### Changed

- **`core_api` requirement raised to `>=1.8 <2.0`**, for core-generated
  getters and core's `_wb_gh_release_asset_url` (`CORE_API_VERSION` 1.8,
  D90), which replaces this module's own copy.

## [0.3.1] - 2026-09-25

### Security

- **OpenDeck and NotesHub installers no longer install unverified
  packages as root.** `install-opendeck` now prefers the verified Flathub
  build (`me.amankhanna.opendeck`, published by upstream) when `flatpak`
  is available, falling back to the release RPM/DEB only if that fails.
  Both `install-opendeck` and `install-noteshub` now verify every
  downloaded RPM/DEB against the SHA-256 GitHub publishes for it
  (`_wb_fetch_verified`/`_wb_gh_asset_digest`, workbench-core Core API
  1.4) before installing, and refuse to install a package with no
  published digest rather than silently falling back to an unverified
  download. NotesHub has no Flathub listing, so only the digest
  verification applies there. See security review M3.

## [0.3.0] - 2026-09-23

### Added

- **Manual `workflow_dispatch` release override.** `release.yml` now
  accepts a `bump_type` (patch/minor/major) input to force a release
  through `workbench-core`'s reusable `module-release.yml`, regardless of
  what Conventional Commits since the last tag would compute — a floor,
  never a downgrade of a higher severity already pending. Manual dispatch
  only runs from `main`. See `workbench-core`'s `docs/decisions-log.md` D67.

- **Agent-instruction files** (`AGENTS.md`, `CLAUDE.md`,
  `.github/copilot-instructions.md`,
  `.claude/skills/conventional-commits/SKILL.md`) — ports
  `workbench-core`'s D32 agent-instruction topology to this repo. See
  `workbench-core`'s `docs/decisions-log.md` D58.
- **Repo governance files** (`.github/PULL_REQUEST_TEMPLATE.md`,
  `.github/ISSUE_TEMPLATE/{bug_report,feature_request,config}.yml`,
  `.github/CODEOWNERS`, `CONTRIBUTING.md`, `SECURITY.md`) — ports
  `workbench-core`'s D31 governance-file topology to this repo,
  piloted on `workbench-git` first. See `workbench-core`'s
  `docs/decisions-log.md` D60.

## [0.2.0] - 2026-09-09

### Added

- Added `installed-flatpak` — reports install status to `wb tools upgrade`/
  `list --status` (workbench-core §12 D43).
  `install-opendeck`/`install-opendeck-version`/`install-noteshub`/
  `install-noteshub-version` deliberately have no predicate — see PR
  description for why.

## [0.1.0] - 2026-09-09

### Added

- Initial decomposition from `workbench-precursor` (Wave C):
  `list-opendeck-releases`/`list-noteshub-releases` (interactive),
  `install-opendeck`/`install-opendeck-version`/`install-noteshub`/
  `install-noteshub-version`/`install-flatpak` (`wb tools`).

### Changed

- Split `list-opendeck-releases`/`list-noteshub-releases` out of
  `installers.sh` into a new `shell/desktop.sh` (`register.shell`, tier:
  tools) — `wb tools` only sources `register.installers[].src` files
  transiently, to invoke one `install-<name>` function at a time, so a
  read-only helper living only in `installers.sh` would never actually be
  reachable from an interactive shell.
- Dropped the precursor's `DOTFILES_OPTIONAL_INSTALLERS=true` gate —
  registering this module at all (`wb add desktop`) is the equivalent
  opt-in under `workbench-core`'s model.
- `WORKBENCH_OS`/`WORKBENCH_DISTRO`/`WORKBENCH_ARCH` replace
  `DOTFILES_OS`/`DOTFILES_DISTRO`.
