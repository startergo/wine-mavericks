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

## Double-click launcher

`launcher/` builds *Wine Mavericks.app*, a CrossOver-style front end: double-click to
run programs, manage bottles and make one-click apps for installed programs. See
[launcher/README.md](launcher/README.md).

## Status

The i386-darwin and 10.9 compatibility patches are in `patches/` (0001-0008). Without them the build fails:
Wine 11.23 has no 32-bit macOS code paths left. The toolchain, dependency and packaging steps are what this
first version sets up.
