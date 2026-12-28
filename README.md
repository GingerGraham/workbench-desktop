# workbench-desktop

Installs desktop apps on Linux, such as Audacity, Joplin, LM Studio, OpenDeck and NotesHub, so each arrives with a menu entry, a checked download where its project allows one, and a way to update it later with one command.

## Why use it

- You want an AppImage to behave like an installed app. Gear Lever gives it a menu entry and an icon, and `wb tools upgrade joplin` updates it.
- You want to know what was checked before an app was installed. A download from GitHub is compared with the SHA-256 GitHub publishes for it, and refused without one. The apps that publish no checksum are named, and the installer says so each time.
- You want Flatpak and Flathub set up once, in a known way, so other tools that need them work.
- You want the latest release of an app with no manual download, and no version to remember.

## Install

Needs [workbench-core](https://github.com/GingerGraham/workbench-core) only. Only the `full` bundle includes it, so most people add it with `wb add`.

```sh
wb add desktop
```

New to workbench? Start with [Getting started](https://github.com/GingerGraham/workbench-core/blob/main/docs/guide/getting-started.md).

## Quick start

```sh
wb tools install flatpak gearlever     # leave out flatpak if you already have it
wb tools install audacity joplin       # download, check, integrate, set up updates
wb tools upgrade joplin                # later: update when there is a newer release
gearlever --list-installed             # what Gear Lever manages
wb functions                           # everything this module defines
```

## What it does

### AppImages through Gear Lever

`wb tools install audacity`, `joplin`, `internxt`, `lmstudio` and `bionic` each download the current AppImage, integrate it with [Gear Lever](https://github.com/mijorus/gearlever), and tell Gear Lever where its updates come from. After that Gear Lever owns the app. See [AppImages through Gear Lever](docs/appimages.md).

### OpenDeck and NotesHub

`wb tools install opendeck` installs OpenDeck from Flathub, or from its release package if that fails. `wb tools install noteshub` installs NotesHub from its release package. Both packages are checked against GitHub's SHA-256 before they are installed as root. `list-opendeck-releases` and `list-noteshub-releases` show the newest release tags. See [Reference](docs/reference.md#opendeck).

### Flatpak

`wb tools install flatpak` installs Flatpak with your package manager and adds the Flathub remote. See [Reference](docs/reference.md#flatpak).

## Guides

| Page | Read it when | In the shell |
|---|---|---|
| [AppImages through Gear Lever](docs/appimages.md) | You are installing an AppImage, or one will not open or will not update. | `wb module docs desktop appimages` |
| [Reference](docs/reference.md) | You want every function, installer, setting and file, or the details of OpenDeck, NotesHub and Flatpak. | `wb module docs desktop reference` |

## Works with

- [workbench-security](https://github.com/GingerGraham/workbench-security): its [password managers](https://github.com/GingerGraham/workbench-security/blob/main/docs/password-managers.md) page installs the Bitwarden desktop app from Flathub when Flatpak and a Flathub remote are set up, which `wb tools install flatpak` provides here.
- [workbench-devtools](https://github.com/GingerGraham/workbench-devtools): the code editors, VS Code and Zed, install from there, next to `open-workspace`.

## Requirements

- Linux. AppImages, Gear Lever and Flatpak are Linux only. On macOS the installers stop with a message. Only `list-opendeck-releases` and `list-noteshub-releases` work.
- `sudo`, or `run0` where `sudo` is not available to you, for installers that add a package. AppImage installs need no root.
- `curl`. AppImages also need FUSE 2 to start. The installer names the package if it is missing, and installs nothing.
- x86-64 for most apps, and ARM for some. See the table in [AppImages through Gear Lever](docs/appimages.md#how-it-works).

## Working on this module

See [CONTRIBUTING.md](CONTRIBUTING.md), [CHANGELOG.md](CHANGELOG.md) and [SECURITY.md](SECURITY.md).
