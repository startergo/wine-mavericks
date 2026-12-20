#!/bin/bash
# Build "Wine Mavericks.app". Run it on OS X 10.9 (or any macOS that should run the
# app): osacompile makes the applet with the system's own AppleScript runner, so an
# app built on 10.9 runs on 10.9.
#
#   ./build-app.sh [-o OUTPUT_DIR] [-w WINE]
#
#   -o  where to put the app (default: the current folder)
#   -w  a Wine build to bundle inside the app, as an unpacked folder (with bin/wine)
#       or a release tarball. Without it the app asks for the Wine folder on first run.
set -e

here="$(cd "$(dirname "$0")" && pwd)"
out="$PWD"
wine=""
while getopts "o:w:" opt; do
    case "$opt" in
        o) out="$OPTARG" ;;
        w) wine="$OPTARG" ;;
        *) echo "usage: $0 [-o OUTPUT_DIR] [-w WINE_DIR_OR_TARBALL]" >&2; exit 1 ;;
    esac
done

app="$out/Wine Mavericks.app"
plist="$app/Contents/Info.plist"
pb=/usr/libexec/PlistBuddy

rm -rf "$app"
osacompile -o "$app" "$here/main.applescript"
cp "$here/winelauncher.sh" "$app/Contents/Resources/"
chmod +x "$app/Contents/Resources/winelauncher.sh"
cp "$here/WineMavericks.icns" "$app/Contents/Resources/droplet.icns"

$pb -c "Set :CFBundleName Wine Mavericks" "$plist" 2>/dev/null || $pb -c "Add :CFBundleName string Wine Mavericks" "$plist"
$pb -c "Delete :CFBundleIdentifier" "$plist" 2>/dev/null || true
$pb -c "Add :CFBundleIdentifier string org.winehq.mavericks.launcher" "$plist"
$pb -c "Delete :LSMinimumSystemVersion" "$plist" 2>/dev/null || true
$pb -c "Add :LSMinimumSystemVersion string 10.9" "$plist"
# Offer the app in Finder's "Open With" for Windows programs.
$pb -c "Delete :CFBundleDocumentTypes" "$plist" 2>/dev/null || true
$pb -c "Add :CFBundleDocumentTypes array" "$plist"
$pb -c "Add :CFBundleDocumentTypes:0 dict" "$plist"
$pb -c "Add :CFBundleDocumentTypes:0:CFBundleTypeName string Windows Program" "$plist"
$pb -c "Add :CFBundleDocumentTypes:0:CFBundleTypeRole string Viewer" "$plist"
$pb -c "Add :CFBundleDocumentTypes:0:LSHandlerRank string Alternate" "$plist"
$pb -c "Add :CFBundleDocumentTypes:0:CFBundleTypeExtensions array" "$plist"
i=0
for ext in exe EXE msi MSI bat BAT lnk LNK com COM; do
    $pb -c "Add :CFBundleDocumentTypes:0:CFBundleTypeExtensions:$i string $ext" "$plist"
    i=$((i + 1))
done

if [ -n "$wine" ]; then
    dest="$app/Contents/Resources/wine"
    mkdir -p "$dest"
    if [ -d "$wine" ]; then
        ditto "$wine" "$dest"
    else
        tar -xf "$wine" -C "$dest"
    fi
    [ -x "$dest/bin/wine" ] || { echo "no bin/wine in $wine" >&2; exit 1; }
fi

touch "$app"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
[ -x "$lsregister" ] && "$lsregister" -f "$app" || true
echo "built $app"
