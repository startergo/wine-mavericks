# Wine for OS X 10.9 Mavericks (32-bit)

CI that builds current Wine (default `wine-11.23`) as a **32-bit (i386) macOS host build** that runs on
OS X 10.9, for 32-bit Windows programs in WinXP/Win7 32-bit prefixes.

Upstream Wine no longer supports 32-bit macOS hosts, and its macOS WoW64 mode needs kernel features from
Catalina. This repo restores the i386 host build with the patches in [`patches/`](patches/).

## How the build works

It runs on an Ubuntu GitHub runner and cross-compiles:

1. [`scripts/setup-osxcross.sh`](scripts/setup-osxcross.sh) builds [osxcross](https://github.com/tpoechtrager/osxcross)
   with the **MacOSX10.13 SDK**, the last SDK that still ships i386 libraries. The result is cached.
2. [`scripts/build-deps.sh`](scripts/build-deps.sh) cross-builds FreeType for i386, minimum 10.9.
3. [`scripts/build-wine.sh`](scripts/build-wine.sh) fetches Wine from the GitHub mirror, applies `patches/*.patch`,
   builds the native build tools, then configures with `--host=i386-apple-darwin17 --enable-archs=i386`,
   `-mmacosx-version-min=10.9`, Vulkan off (no Metal on 10.9); OpenGL comes from the Mac driver's CGL path (`--without-opengl` only disables EGL), and packages `dist/*.tar.xz`.

Every push builds and uploads the package as a workflow artifact. Pushing a `v*` tag also publishes a release.
A manual run publishes one too (tag `<wine_ref>-mavericks-r<run number>`, padded to three digits such as `r015`), unless you untick **release**;
manual runs from a branch other than `main` are published as pre-releases.
Run it by hand from **Actions → Build Wine for Mavericks (i386) → Run workflow**, with any Wine tag.

## Running it locally

On Ubuntu 24.04 with the packages listed in the workflow:

```sh
./scripts/setup-osxcross.sh   # once, into ~/osxcross
./scripts/build-deps.sh
./scripts/build-wine.sh       # WINE_REF=wine-11.23 by default
```

## Double-click launcher (Wine Mavericks.app)

[`launcher/`](launcher/) builds **Wine Mavericks.app**, a CrossOver-style front end, so you don't need
Terminal to run Windows programs:

- **Double-click the app** for a menu: run a Windows program or installer, open a program installed in a
  bottle, make a new bottle (Windows XP, 7, 10, 98 or 2000), or open a bottle's tools (Wine configuration,
  Control Panel, Registry Editor, Task Manager, file manager, command prompt, C: drive in Finder).
- **Drop `.exe`, `.msi`, `.bat` or `.lnk` files on the app**, or choose it in Finder's *Open With* menu.
  *Get Info > Open with > Change All* makes every `.exe` open with it.
- **One-click program apps.** After a program starts, the app offers to make a small Mac app for it in
  `~/Applications/Wine Programs`. Double-click that app, or keep it in the Dock, to start the program in
  the right bottle.

A bottle is a Wine prefix with its own C: drive, registry and Windows version. Bottles live in
`~/Library/Application Support/Wine Mavericks/Bottles`, as folders the app made or as links to prefixes you
already have (*Settings > Add an existing Wine prefix*). Program output goes to
`~/Library/Logs/Wine Mavericks`.

### Installing it

Build the app on the 10.9 Mac itself, because `osacompile` there makes an applet that 10.9 can run. Get
this repository's `launcher/` folder onto that Mac (with `git clone`, or copied over from a newer Mac if
10.9 can't reach GitHub), then:

```sh
cd wine-mavericks/launcher
./build-app.sh -o /Applications                     # asks for the Wine folder on first run
./build-app.sh -o /Applications -w ~/wine-11.23     # or bundle an unpacked Wine build inside the app
./build-app.sh -o /Applications -w wine-11.23-mavericks-i386.tar.xz   # or a release tarball
```

A release tarball of this repo unpacks into a Wine folder like this:
`mkdir ~/wine-11.23 && tar -xf wine-11.23-mavericks-i386.tar.xz -C ~/wine-11.23`. Without `-w`, the app
asks on first run for that folder (the one with `bin/wine` inside). With `-w`, the app is self-contained (about 900 MB). More detail is in
[launcher/README.md](launcher/README.md).

## Status

The i386-darwin and 10.9 compatibility patches are in `patches/` (0001-0008). Without them the build fails:
Wine 11.23 has no 32-bit macOS code paths left. The toolchain, dependency and packaging steps are what this
first version sets up.
