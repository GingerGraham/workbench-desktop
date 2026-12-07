# workbench-desktop

GUI desktop app installers + Flatpak, for the
[`workbench`](https://github.com/GingerGraham/workbench-core) ecosystem.

An **ecosystem module** (`workbench-core` ARCHITECTURE.md §2) — meaningless
standalone. Requires `workbench-core` installed first:

```sh
wb add desktop
```

## What this gives you

- `list-opendeck-releases`/`list-noteshub-releases` — interactive helpers.
- `gearlever`, and AppImages it manages: `audacity`, `joplin`, `internxt`,
  `lmstudio`, `bionic` — see [AppImages through Gear Lever](#appimages-through-gear-lever).
- Installers for `opendeck`, `noteshub` and `flatpak` — `wb tools install
  <name>` to install the latest release, `wb tools upgrade <name>` to
  update an app you already have. There is no version pin.
- `wb tools list --status` and `wb tools upgrade` see OpenDeck as
  installed when its Flatpak (user or system) is installed or the
  `opendeck` binary is on `PATH`, or its `opendeck` RPM/DEB package is
  installed. NotesHub is seen as installed from its `NotesHub` RPM or
  `noteshub` DEB package.

## AppImages through Gear Lever

[Gear Lever](https://github.com/mijorus/gearlever) integrates AppImages
with the desktop (menu entry, icon, a home under `~/AppImages`) and keeps
them updated. Workbench installs it from Flathub, then installs AppImages
through it with their update source already set, so one command gets you
the current release and automatic updates:

```sh
wb tools install flatpak gearlever    # flatpak only if you don't have it
wb tools install audacity joplin internxt lmstudio bionic
```

| Tool | App | Updates from | Architectures |
|---|---|---|---|
| `audacity` | Audacity | GitHub releases, `audacity/audacity` | x86_64, aarch64 |
| `joplin` | Joplin | GitHub releases, `laurent22/joplin` | x86_64 |
| `internxt` | Internxt Drive | GitHub releases, `internxt/drive-desktop-linux` | x86_64 |
| `lmstudio` | LM Studio | lmstudio.ai's latest-release URL | x86_64, aarch64 |
| `bionic` | Bionic (LM Studio's agent app) | lmstudio.ai's latest-release URL | x86_64, aarch64 |

What one `wb tools install <app>` does:

1. Downloads the current AppImage. A GitHub download is checked against
   the SHA-256 GitHub publishes for it, and refused without one. LM Studio
   and Bionic publish no checksum, so those downloads are checked by HTTPS
   alone, and the installer says so.
2. Integrates it with Gear Lever (`gearlever --integrate`).
3. Sets its update source in Gear Lever (`gearlever --set-update-source`).

From then on Gear Lever owns the app: update it from Gear Lever's window,
with `gearlever --update --all`, or with `wb tools upgrade <app>`. Running
`wb tools install <app>` again, or `wb tools upgrade <app>`, re-applies the
update source workbench declares (so an app you integrated by hand picks it
up) and updates the app only when Gear Lever reports a newer release. Gear
Lever won't update a running app; close it and run the command again.
Remove an app in Gear Lever, or with `gearlever --remove <file>`.

Updates are Gear Lever's, so they are checked Gear Lever's way: it uses
GitHub's SHA-256 digest to tell whether there's a newer release, but checks
the downloaded update by HTTPS alone (Gear Lever 4.6.2). Only workbench's
first download is checked against the digest.

Most AppImages need FUSE 2 to start. If `libfuse.so.2` is missing, the
installer says which package provides it (`fuse-libs` on Fedora); it
doesn't install it.

The `gearlever` command runs the Flatpak's CLI (upstream suggests an alias
for this). It isn't defined when you already have a `gearlever` command,
alias or function.

`install-flatpak` is grouped here rather than `workbench-devtools`:
Flatpak exists specifically to distribute GUI applications, so it belongs
with its consumers.

## Deliberate change from the precursor

The precursor gated this whole file behind
`DOTFILES_OPTIONAL_INSTALLERS=true` on top of `loader.sh`'s own
optional-tier registration — a second, redundant opt-in for a grab-bag
file mixing unrelated apps. `workbench-core` has no equivalent second
gate: registering this module at all (`wb add desktop`) *is* the opt-in,
so that extra layer is dropped rather than ported.

## Requires

Nothing at install time — each app is installed via its own
`install-<name>` function, run with `wb tools install <name>`.
