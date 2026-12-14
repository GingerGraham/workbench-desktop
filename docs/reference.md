# Reference

Every function, installer, setting and file this module provides. Functions link to the page that explains them. OpenDeck, NotesHub and Flatpak are explained here.

## Functions

| Function | What it does | Explained in |
|---|---|---|
| `gearlever [args...]` | Runs Gear Lever's command-line tool from its Flatpak. Defined when your shell has no `gearlever` command, alias or function. | [AppImages](appimages.md#gear-lever-itself) |
| `gearlever-update [--if-installed]` | Updates every app Gear Lever manages that has an update waiting, including apps you integrated yourself. `--if-installed` exits quietly when Gear Lever is not installed. `distro-update` runs it. | [AppImages](appimages.md#updating) |
| `list-opendeck-releases` | Prints the ten newest OpenDeck release tags, newest first, from GitHub. | [Below](#opendeck) |
| `list-noteshub-releases` | Prints the ten newest NotesHub release tags, newest first, from GitHub. | [Below](#noteshub) |
| `get-desktop-functions` | Lists the functions this module defines. | |

`wb functions` shows everything above, and lists `gearlever` and `gearlever-update` as waiting for Gear Lever until it is installed. This module defines no aliases.

## Installers

Run installers with `wb tools install <name>`. Running the command again upgrades the app, and `wb tools upgrade <name>` does the same. There is no version pin: you always get the latest release. `wb tools list --status` shows which are installed. [Commands](https://github.com/GingerGraham/workbench-core/blob/main/docs/guide/commands.md#wb-tools) in the core guide explains `wb tools`.

"Checked" means the download is compared with a SHA-256 digest that its project publishes on GitHub, and the installer stops if there is none to compare with. That proves the file arrived intact. It does not prove the project's release is trustworthy.

| Installer | Installs | Verification | Explained in |
|---|---|---|---|
| `gearlever` | Gear Lever, from Flathub. | Flathub's own. | [AppImages](appimages.md#gear-lever-itself) |
| `audacity` | The Audacity AppImage, through Gear Lever. | **Checked.** | [AppImages](appimages.md) |
| `joplin` | The Joplin AppImage, through Gear Lever. | **Checked.** | [AppImages](appimages.md) |
| `internxt` | The Internxt Drive AppImage, through Gear Lever. | **Checked.** | [AppImages](appimages.md) |
| `lmstudio` | The LM Studio AppImage, through Gear Lever. | None. HTTPS only, and the installer says so. | [AppImages](appimages.md) |
| `bionic` | The Bionic AppImage, through Gear Lever. | None. HTTPS only, and the installer says so. | [AppImages](appimages.md) |
| `opendeck` | OpenDeck, from Flathub or the release package. | Flathub's own, or **checked**. | [Below](#opendeck) |
| `noteshub` | NotesHub, from the release package. | **Checked.** | [Below](#noteshub) |
| `flatpak` | Flatpak, and the Flathub remote. | Your distribution's package checks. | [Below](#flatpak) |

Installers that add a package run that step as root, through `sudo`, or `run0` where `sudo` is not available to you.

`wb tools list --status` and `wb tools upgrade` see an app as installed in these ways:

| App | Seen as installed when |
|---|---|
| OpenDeck | Its Flatpak is installed (for your user or the whole system), or the `opendeck` command is on `PATH`, or its `opendeck` RPM or DEB package is installed. |
| NotesHub | Its `NotesHub` RPM, or its `noteshub` DEB package, is installed. |
| An AppImage | Gear Lever lists it. If Gear Lever does not answer, the answer is "don't know", and `wb tools upgrade` leaves the app alone. |
| Flatpak | The `flatpak` command is on `PATH`. |

### OpenDeck

```sh
wb tools install opendeck
list-opendeck-releases
```

OpenDeck is an app for controlling a Stream Deck. The installer prefers its Flathub build, because Flathub signs it, over installing a package as root.

1. On Linux with `flatpak` installed, it runs `flatpak install` from `flathub` for your user, and for the whole system if that fails.
2. If both fail, or there is no Flatpak, it warns and falls back to the release package: a `.deb` on `apt` systems, an `.rpm` on `dnf`, `yum` and `zypper` systems, matching your architecture (x86-64 or ARM).
3. The package is **checked** against the SHA-256 GitHub publishes for it. If GitHub shows none, the installer refuses to install it. It is installed as root.

On any other package manager (Arch, or Homebrew on macOS) with no Flatpak route that worked, the installer stops with "No native package". It does not build from source.

`list-opendeck-releases` prints the ten newest release tags from GitHub. It is for looking only. The installer has no way to ask for an older release. If GitHub refuses the request, `curl` prints its error and nothing is listed.

### NotesHub

```sh
wb tools install noteshub
list-noteshub-releases
```

NotesHub installs only from its release package: a `.deb` on `apt` systems for x86-64 or ARM, and an `.rpm` on `dnf`, `yum` and `zypper` systems for x86-64 only. The package is **checked** against the SHA-256 GitHub publishes for it, and refused if GitHub shows none. It is installed as root. Any other package manager stops with "No supported install method".

`list-noteshub-releases` prints the ten newest release tags, as above.

### Flatpak

```sh
wb tools install flatpak
```

Flatpak is a way to install desktop apps in their own sandbox. It is here because it exists to distribute GUI apps, which this module installs. The installer is Linux only.

- If `flatpak` is not installed, it installs it with your package manager: `dnf` or `yum` (RHEL family), `apt-get` (Debian family, and it also tries `gnome-software-plugin-flatpak`, ignoring failure), `zypper` or `pacman`. Any other distribution stops with a message. If `flatpak` is already installed, it says so and goes on.
- It then adds the Flathub remote, unless a `flathub` remote already exists for your user or the whole system. It tries your user first, which needs no root, and falls back to the whole system, as root.
- It ends by saying that a session restart may be needed before you install apps.

## Settings

This module has no settings of its own. It reads one standard variable.

| Name | Default | Effect |
|---|---|---|
| `XDG_CACHE_HOME` | `~/.cache` | Where AppImages are staged, in `workbench/appimages/`, before Gear Lever takes them. |

## Files

| File or folder | Who owns it | Does an update touch it? |
|---|---|---|
| The module's shell files | workbench, loaded at shell start | Yes. Do not edit them. |
| `${XDG_CACHE_HOME:-~/.cache}/workbench/appimages/` | The installers. Empty after each install. | Safe to delete. |
| Gear Lever, the apps it manages, `~/AppImages` | Gear Lever | Only by Gear Lever, or `wb tools upgrade <app>` |
| OpenDeck's Flatpak, Flathub remote | Flatpak | Only by `flatpak`, or by running the installer again |
| OpenDeck and NotesHub packages | Your package manager | Only by running the installer again |

Removing the module (`wb remove desktop`) does not uninstall any app, Gear Lever or Flatpak.

## Related

- [AppImages through Gear Lever](appimages.md): the concepts behind the AppImage installers.
