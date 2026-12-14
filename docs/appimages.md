# AppImages through Gear Lever

This page covers installing desktop apps that ship as AppImages, how Gear Lever keeps them updated, and what to do when an install or an update stops. Read it before you install Audacity, Joplin, Internxt Drive, LM Studio or Bionic, and when an app will not open or will not update.

## The problem

An **AppImage** is a desktop app in a single file. You download it, mark it as runnable and start it. That is simple, and it leaves three jobs for you. The app has no menu entry or icon. Nothing tells you when a new version appears. And each download is a file from the internet that you run as yourself, so you want to know it is the one the project published.

**Gear Lever** is a Flatpak app that does these jobs. It gives each AppImage a menu entry and an icon, keeps the files in one folder (`~/AppImages`), and updates them.

Workbench installs Gear Lever, and then installs each AppImage through it, with the update source already set. One command gets the current release with a menu entry, and the app stays current afterwards.

## How it works

Each install downloads the AppImage, hands it to Gear Lever, and tells Gear Lever where its updates come from. After that Gear Lever owns the app.

Gear Lever comes from Flathub, so these installs need Flatpak with the Flathub remote set up. `wb tools install flatpak` does that. See [Flatpak](reference.md#flatpak).

| Tool | App | Updates from | Architectures |
|---|---|---|---|
| `audacity` | Audacity | GitHub releases, `audacity/audacity` | x86-64, ARM (aarch64) |
| `joplin` | Joplin | GitHub releases, `laurent22/joplin` | x86-64 |
| `internxt` | Internxt Drive | GitHub releases, `internxt/drive-desktop-linux` | x86-64 |
| `lmstudio` | LM Studio | lmstudio.ai's latest-release address | x86-64, ARM (aarch64) |
| `bionic` | Bionic, LM Studio's agent app | lmstudio.ai's latest-release address | x86-64, ARM (aarch64) |

All of these are Linux only. An app that publishes no AppImage for your architecture stops with a message that says so.

## Walkthrough

```sh
wb tools install flatpak gearlever    # leave out flatpak if you already have it
wb tools install audacity joplin
gearlever --list-installed
```

What `wb tools install audacity` does:

1. **Downloads the current AppImage** into a staging folder under `~/.cache/workbench/appimages/`.
   - For Audacity, Joplin and Internxt, the download is checked against the SHA-256 that GitHub publishes for the file. The install stops if GitHub shows none, or if more than one file in the release matches.
   - LM Studio and Bionic publish no checksum, so their downloads are checked by HTTPS alone. The installer warns about this each time.
2. **Integrates it** with `gearlever --integrate`. Gear Lever copies the file into its own folder and creates the menu entry. The staged copy is removed.
3. **Sets its update source** with `gearlever --set-update-source`, and checks that Gear Lever reports it.
4. **Warns if FUSE 2 is missing.** Most AppImages need FUSE 2 (`libfuse.so.2`) to start. The installer names the package and installs nothing: `fuse-libs` on Fedora and RHEL, `libfuse2` on Debian (`libfuse2t64` on Ubuntu 24.04 and later), `fuse2` on Arch, `libfuse2` on SUSE.

## Updating

```sh
wb tools upgrade audacity
gearlever-update
```

From the first install on, Gear Lever owns the app. You can update it three ways: from Gear Lever's window, with `gearlever-update` for every app at once, or with `wb tools upgrade <app>` for one of the apps above.

Running `wb tools install <app>` again, or `wb tools upgrade <app>`, does two things. It sets the update source workbench declares again, so an app you integrated by hand picks one up. Then it updates the app, only when Gear Lever reports a newer release.

`gearlever-update` asks Gear Lever which apps have an update waiting, then updates those. It covers every app Gear Lever manages, including ones you integrated yourself that workbench has no installer for. An app with no update source set in Gear Lever has nothing to check, so it is left alone. `distro-update` runs `gearlever-update` after Flatpak, so one command updates the system, Flatpak, and these apps.

Gear Lever will not update a running app. Close the app, and run the command again. When Gear Lever skips a running app, the command says so and returns an error. `gearlever-update` updates the other apps first, then returns an error.

**How updates are checked.** Updates are Gear Lever's, so Gear Lever checks them its own way. For GitHub releases it uses GitHub's SHA-256 digest to tell whether there is a newer release, but it checks the downloaded update by HTTPS alone (as of Gear Lever 4.6.2). Only workbench's first download is checked against the digest.

### Gear Lever itself

`wb tools install gearlever` installs Gear Lever from Flathub: for your user first, and for the whole system if that fails. Run it again to update. If Gear Lever is already installed from outside Flatpak, such as the AUR, the command leaves it to the package manager that owns it. Workbench needs Gear Lever 4.6.0 or newer, because it reads Gear Lever's JSON app list. If yours is older, the installer says to update it.

The `gearlever` command runs the Flatpak's command-line tool. Upstream suggests an alias for this. It is defined when your shell has no `gearlever` command, alias or function already, and it prints "Gear Lever isn't installed" with exit status 127 when there is none. A copy that you installed yourself is used as it is.

## Choosing and removing

### Apps you integrated before workbench

Workbench finds an app by the name Gear Lever lists it under (`gearlever --list-installed`). If you already integrated Audacity, Joplin, Internxt Drive, LM Studio or Bionic, `wb tools install <app>` or `wb tools upgrade <app>` recognises it, does not download it again, and updates it. It also sets the update source workbench declares for that app, which replaces any source you chose in Gear Lever.

If Gear Lever lists your copy under a different name than the one in the table above, workbench does not recognise it. `wb tools install <app>` then integrates a second copy. Remove the copy you do not want in Gear Lever. `gearlever-update` is not affected, because it works from Gear Lever's own list.

Gear Lever must hold one copy of an app. If it already has more than one copy of an app integrated, `wb tools install <app>` stops and lists the copies. Remove the ones you do not want in Gear Lever, then run it again.

Remove an app in Gear Lever, or with `gearlever --remove <file>`. Workbench does not remove apps.

## When something goes wrong

| Message or symptom | Cause | What to do |
|---|---|---|
| "installs through Gear Lever, which isn't installed. Run: wb tools install …" | Gear Lever, or Flatpak or its Flathub remote, is missing. The command in the message includes `flatpak` when that is missing too. | Run the command it prints. |
| "Gear Lever gave no JSON app list" | Gear Lever is older than 4.6.0. | `wb tools upgrade gearlever`, or update it with the package manager that installed it. |
| "Gear Lever couldn't check for updates (it found no internet connection)" | Gear Lever reached no network. | Try again when you are online. |
| "… is running, so Gear Lever didn't update it" | Gear Lever skips a running app. | Close the app and run `wb tools upgrade <app>`. |
| "Gear Lever lists … as …, not …" | Gear Lever shows the app under another name than workbench expects. `wb tools list --status` will not see the app until the module is changed. | Report it. The app itself is installed. |
| The app does not open | FUSE 2 is missing. | Install the package named in the installer's warning. |
| "No published SHA-256 for …" | GitHub published no digest for that file. The install stops. | Nothing to do on your side. Try again after the project publishes a digest. |

## Files and undoing it

| What | Where |
|---|---|
| Gear Lever | The Flatpak `it.mijorus.gearlever` |
| Integrated apps, menu entries, icons | Gear Lever's folder (`~/AppImages`) and your menu. Gear Lever owns them. |
| Staging folder, removed after each install | `${XDG_CACHE_HOME:-~/.cache}/workbench/appimages/` |

`wb remove desktop` does not uninstall Gear Lever or any app.

## Related

- [Reference](reference.md): every function and installer, including OpenDeck, NotesHub and Flatpak.
- [Password managers](https://github.com/GingerGraham/workbench-security/blob/main/docs/password-managers.md): the Bitwarden desktop app installs from Flathub when Flatpak and a Flathub remote are set up, which `wb tools install flatpak` provides.
- [Gear Lever](https://github.com/mijorus/gearlever): upstream's documentation.
