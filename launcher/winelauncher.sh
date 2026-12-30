#!/bin/bash
# Back end of "Wine Mavericks.app". The AppleScript front end calls this with one
# subcommand per action; it also works from Terminal. Written for the bash 3.2 that
# ships with OS X 10.9.
#
# Settings and bottles live in ~/Library/Application Support/Wine Mavericks:
#   settings   shell-quoted KEY=value lines (WINE_DIR, DEFAULT_BOTTLE, DEBUG, LAUNCHER_DIR)
#   Bottles/   one entry per bottle: a Wine prefix folder, or a symlink to one
# Program logs go to ~/Library/Logs/Wine Mavericks.

RES="$(cd "$(dirname "$0")" && pwd)"
SUPPORT="$HOME/Library/Application Support/Wine Mavericks"
BOTTLES="$SUPPORT/Bottles"
SETTINGS="$SUPPORT/settings"
LOGS="$HOME/Library/Logs/Wine Mavericks"

WINE_DIR=""
DEFAULT_BOTTLE=""
DEBUG=0
LAUNCHER_DIR="$HOME/Applications/Wine Programs"

mkdir -p "$BOTTLES" "$LOGS"
[ -f "$SETTINGS" ] && . "$SETTINGS"

die() { echo "$*" >&2; exit 1; }

save_settings() {
    {
        printf 'WINE_DIR=%q\n' "$WINE_DIR"
        printf 'DEFAULT_BOTTLE=%q\n' "$DEFAULT_BOTTLE"
        printf 'DEBUG=%q\n' "$DEBUG"
        printf 'LAUNCHER_DIR=%q\n' "$LAUNCHER_DIR"
    } > "$SETTINGS.tmp" && mv "$SETTINGS.tmp" "$SETTINGS"
}

# A Wine copy bundled inside the app always wins; remember it so the small
# program launchers (which carry no Wine of their own) use the same one.
find_wine() {
    if [ -x "$RES/wine/bin/wine" ]; then
        if [ "$WINE_DIR" != "$RES/wine" ]; then WINE_DIR="$RES/wine"; save_settings; fi
    fi
    [ -n "$WINE_DIR" ] && [ -x "$WINE_DIR/bin/wine" ] || return 1
    WINE="$WINE_DIR/bin/wine"
    WINESERVER="$WINE_DIR/bin/wineserver"
}

need_wine() { find_wine || die "Wine was not found. Choose the Wine folder in Settings."; }

clean_name() { printf '%s' "$1" | tr '/:' '--' | sed 's/^[ .]*//; s/[ ]*$//'; }

bottle_dir() {
    [ -n "$1" ] || die "No bottle given."
    [ -d "$BOTTLES/$1" ] || die "There is no bottle called \"$1\"."
    printf '%s\n' "$BOTTLES/$1"
}

set_env() {
    export WINEPREFIX
    WINEPREFIX="$(bottle_dir "$1")" || exit 1
    if [ "$DEBUG" = 1 ]; then unset WINEDEBUG; else export WINEDEBUG=-all; fi
}

# Programs made with an old Flash projector (the splash screen of 3DMark Vantage) unpack
# into Temp/wrdNNNN.~lk and quit at once when that folder is there already. The name comes
# from the time since the Mac was started, so one that a killed program left behind gets
# in the way again after the next restarts. Remove those that nothing has open.
clean_leftovers() {
    local d now
    now="$(date +%s)"
    for d in "$WINEPREFIX"/drive_c/users/*/AppData/Local/Temp/wrd*.~lk \
             "$WINEPREFIX"/drive_c/users/*/Local\ Settings/Temp/wrd*.~lk \
             "$WINEPREFIX"/drive_c/users/*/Temp/wrd*.~lk; do
        [ -d "$d" ] && [ ! -L "$d" ] || continue
        # a program that is just starting may not have its files open yet
        [ $((now - $(stat -f %m "$d"))) -gt 5 ] || continue
        [ -n "$(/usr/sbin/lsof -t +D "$d" 2>/dev/null)" ] || rm -rf "$d"
    done
}

# Wine's d3dcompiler_43 gets some shaders of 3DMark Vantage wrong (black squares for the
# asteroids of the second game, one flag instead of twelve). Its installer brings Microsoft's
# DLL, but Wine prefers its own, so make this program use the installed one. Vantage keeps its
# compiled shaders: drop those made before, it makes them again.
setup_vantage() {
    local exe dll="$WINEPREFIX/drive_c/windows/system32/d3dcompiler_43.dll"
    local key='AppDefaults\\3DMarkVantage.exe\\DllOverrides'
    for exe in "$WINEPREFIX"/drive_c/Program\ Files*/Futuremark/3DMark\ Vantage/3DMarkVantage.exe; do
        [ -f "$exe" ] || continue
        # the program is 32-bit, a 64-bit bottle has its DLLs in syswow64
        [ -d "$WINEPREFIX/drive_c/windows/syswow64" ] && dll="$WINEPREFIX/drive_c/windows/syswow64/d3dcompiler_43.dll"
        # Wine's own DLLs say so right after the DOS header
        [ -f "$dll" ] && ! head -c 128 "$dll" | grep -q -a "Wine \(builtin\|placeholder\) DLL" || return 0
        # a choice that is there already stays
        grep -q -F "$key" "$WINEPREFIX/user.reg" 2>/dev/null && return 0
        "$WINE" reg add "HKCU\\Software\\Wine\\AppDefaults\\3DMarkVantage.exe\\DllOverrides" \
            /v d3dcompiler_43 /d native,builtin /f > /dev/null 2>&1 < /dev/null || return 0
        rm -f "$WINEPREFIX/drive_c/ProgramData/Futuremark/3DMark Vantage/cache/"*
        return 0
    done
}

# Start a Wine command in the background, detached from the caller, with its
# output in a log named after the program.
launch() { # bottle logname workdir cmd...
    local bottle="$1" logname="$2" dir="$3"; shift 3
    need_wine
    set_env "$bottle"
    clean_leftovers
    setup_vantage
    local log="$LOGS/$(clean_name "$logname").log"
    {
        echo "=== $(date '+%Y-%m-%d %H:%M:%S')  bottle: $bottle"
        echo "=== $*"
    } >> "$log"
    # nohup: keep the program running when the caller (a Terminal or ssh session) goes away.
    ( cd "$dir" 2>/dev/null || cd "$HOME"; exec nohup "$@" ) >> "$log" 2>&1 < /dev/null &
    disown 2>/dev/null || true
}

cmd_run() { # bottle file [args...]
    local bottle="$1" file="$2"; shift 2
    [ -e "$file" ] || die "File not found: $file"
    case "$file" in /*) ;; *) file="$PWD/$file" ;; esac
    local base dir ext
    base="$(basename "$file")"
    dir="$(dirname "$file")"
    ext="$(printf '%s' "${base##*.}" | tr 'A-Z' 'a-z')"
    need_wine
    case "$ext" in
        exe|com) launch "$bottle" "${base%.*}" "$dir" "$WINE" "$file" "$@" ;;
        msi)     launch "$bottle" "${base%.*}" "$dir" "$WINE" msiexec /i "$file" "$@" ;;
        *)       launch "$bottle" "${base%.*}" "$dir" "$WINE" start /unix "$file" "$@" ;;
    esac
}

cmd_tool() { # bottle tool
    local bottle="$1"
    need_wine
    case "$2" in
        winecfg)  launch "$bottle" winecfg  "$HOME" "$WINE" winecfg ;;
        control)  launch "$bottle" control  "$HOME" "$WINE" control ;;
        regedit)  launch "$bottle" regedit  "$HOME" "$WINE" regedit ;;
        taskmgr)  launch "$bottle" taskmgr  "$HOME" "$WINE" taskmgr ;;
        winefile) launch "$bottle" winefile "$HOME" "$WINE" winefile ;;
        cmd)      launch "$bottle" cmd      "$HOME" "$WINE" wineconsole cmd ;;
        *) die "Unknown tool: $2" ;;
    esac
}

cmd_programs() { # bottle -> "label<TAB>path" lines, Start Menu first, then desktops
    local dir
    dir="$(bottle_dir "$1")" || exit 1
    [ -d "$dir/drive_c" ] || exit 0
    {
        find "$dir/drive_c" -iname '*.lnk' -ipath '*/Start Menu/*' 2>/dev/null | sort
        find "$dir/drive_c" -iname '*.lnk' -ipath '*/Desktop/*' 2>/dev/null | sort
    } | grep -v -i -E '/(uninstall|unins)[^/]*$|readme|read me|website|homepage|web site|/help[^/]*$|documentation/|purchase|forum|feedback|problems|license|manual' \
      | while IFS= read -r f; do
            label="$(basename "$f")"; label="${label%.*}"
            printf '%s\t%s\n' "$label" "$f"
        done | awk -F '\t' '!seen[$1]++'
}

cmd_new_bottle() { # name version(winxp|win7|win10|win98|...)
    local name ver dir
    name="$(clean_name "$1")"; ver="${2:-winxp}"
    [ -n "$name" ] || die "Give the bottle a name."
    dir="$BOTTLES/$name"
    { [ -e "$dir" ] || [ -L "$dir" ]; } && die "A bottle called \"$name\" already exists."
    need_wine
    mkdir "$dir" || die "Could not make the bottle folder."
    export WINEPREFIX="$dir" WINEDEBUG=-all
    # Skip the Mono/Gecko download prompts: they need the network and a newer OS.
    export WINEDLLOVERRIDES="mscoree,mshtml="
    log="$LOGS/new bottle $name.log"
    # On failure, remove the half-made bottle so the name can be used again.
    # (wineserver -k fails when no server is left running, so its status is not checked.)
    fail() {
        "$WINESERVER" -k > /dev/null 2>&1
        rm -rf "$dir" || die "$1 The half-made bottle could not be removed: $dir. See $log"
        die "$1 See $log"
    }
    "$WINE" wineboot -i >> "$log" 2>&1 || fail "Wine could not set up the bottle."
    "$WINE" winecfg -v "$ver" >> "$log" 2>&1 || fail "Wine could not set the Windows version."
    "$WINESERVER" -w >> "$log" 2>&1 || fail "Wine could not finish setting up the bottle."
    [ -n "$DEFAULT_BOTTLE" ] && [ -d "$BOTTLES/$DEFAULT_BOTTLE" ] || { DEFAULT_BOTTLE="$name"; save_settings; }
    echo "$name"
}

cmd_import_bottle() { # name prefix-path
    local name
    name="$(clean_name "$1")"
    [ -n "$name" ] || die "Give the bottle a name."
    [ -d "$2/drive_c" ] && [ -f "$2/system.reg" ] || die "That folder is not a Wine prefix (it needs drive_c and system.reg)."
    { [ -e "$BOTTLES/$name" ] || [ -L "$BOTTLES/$name" ]; } && die "A bottle called \"$name\" already exists."
    ln -s "$(cd "$2" && pwd)" "$BOTTLES/$name" || die "Could not add the bottle."
    [ -n "$DEFAULT_BOTTLE" ] && [ -d "$BOTTLES/$DEFAULT_BOTTLE" ] || { DEFAULT_BOTTLE="$name"; save_settings; }
    echo "$name"
}

cmd_make_launcher() { # bottle file label -> prints the app path
    local bottle="$1" file="$2" label app
    label="$(clean_name "${3:-$(basename "${file%.*}")}")"
    [ -n "$label" ] || die "Give the app a name."
    [ -e "$file" ] || die "File not found: $file"
    case "$file" in /*) ;; *) file="$PWD/$file" ;; esac
    bottle_dir "$bottle" > /dev/null || exit 1
    mkdir -p "$LAUNCHER_DIR"
    app="$LAUNCHER_DIR/$label.app"
    rm -rf "$app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    cp "$RES/winelauncher.sh" "$app/Contents/Resources/"
    for icon in "$RES"/*.icns; do
        [ -f "$icon" ] && { cp "$icon" "$app/Contents/Resources/applet.icns"; break; }
    done
    {
        echo '#!/bin/bash'
        echo "# Made by Wine Mavericks: runs one program in one bottle."
        printf 'BOTTLE=%q\n' "$bottle"
        printf 'PROGRAM=%q\n' "$file"
        echo 'RES="$(cd "$(dirname "$0")/../Resources" && pwd)"'
        echo 'if ! out="$("$RES/winelauncher.sh" run "$BOTTLE" "$PROGRAM" 2>&1)"; then'
        echo '    osascript -e "on run argv" -e "display alert \"Could not start the program\" message (item 1 of argv)" -e "end run" "$out" >/dev/null'
        echo 'fi'
    } > "$app/Contents/MacOS/launch"
    chmod +x "$app/Contents/MacOS/launch" "$app/Contents/Resources/winelauncher.sh"
    local id
    id="$(printf '%s' "$label" | tr -c 'A-Za-z0-9' '-')"
    cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key><string>launch</string>
	<key>CFBundleIdentifier</key><string>org.winehq.mavericks.program.$id</string>
	<key>CFBundleName</key><string>$(printf '%s' "$label" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g')</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleIconFile</key><string>applet</string>
	<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
	<key>LSMinimumSystemVersion</key><string>10.9</string>
</dict>
</plist>
EOF
    touch "$app"
    printf '%s\n' "$app"
}

cmd="${1:-help}"; [ $# -gt 0 ] && shift
case "$cmd" in
    wine-path)      need_wine; printf '%s\n' "$WINE_DIR" ;;
    set-wine)       [ -x "$1/bin/wine" ] || die "That folder has no bin/wine in it."
                    WINE_DIR="$(cd "$1" && pwd)"; save_settings ;;
    bottles)        for b in "$BOTTLES"/*; do [ -d "$b" ] && basename "$b"; done; true ;;
    bottle-path)    bottle_dir "${1:-}" ;;
    default-bottle) [ -n "$DEFAULT_BOTTLE" ] && [ -d "$BOTTLES/$DEFAULT_BOTTLE" ] && echo "$DEFAULT_BOTTLE"; true ;;
    set-default)    bottle_dir "$1" > /dev/null || exit 1; DEFAULT_BOTTLE="$1"; save_settings ;;
    debug)          echo "$DEBUG" ;;
    set-debug)      DEBUG="$1"; save_settings ;;
    run)            [ $# -ge 2 ] || die "usage: run BOTTLE FILE [ARGS...]"; cmd_run "$@" ;;
    tool)           [ $# -ge 2 ] || die "usage: tool BOTTLE TOOL"; cmd_tool "$@" ;;
    programs)       cmd_programs "${1:-}" ;;
    new-bottle)     cmd_new_bottle "${1:-}" "${2:-winxp}" ;;
    import-bottle)  cmd_import_bottle "${1:-}" "${2:-}" ;;
    make-launcher)  [ $# -ge 2 ] || die "usage: make-launcher BOTTLE FILE [LABEL]"; cmd_make_launcher "$@" ;;
    open-c)         d="$(bottle_dir "${1:-}")" || exit 1; open "$d/drive_c" ;;
    stop)           need_wine; set_env "${1:-}"; "$WINESERVER" -k ;;
    logs)           open "$LOGS" ;;
    launcher-dir)   mkdir -p "$LAUNCHER_DIR"; printf '%s\n' "$LAUNCHER_DIR" ;;
    launcher-path)  printf '%s/%s.app\n' "$LAUNCHER_DIR" "$(clean_name "${1:-}")" ;;
    *)
        cat <<EOF
usage: winelauncher.sh COMMAND [ARGS]
  run BOTTLE FILE [ARGS]       run an .exe/.msi/.bat/.lnk in a bottle
  programs BOTTLE              list installed programs (label<TAB>shortcut)
  tool BOTTLE winecfg|control|regedit|taskmgr|winefile|cmd
  bottles | default-bottle | set-default BOTTLE | bottle-path BOTTLE
  new-bottle NAME [winxp|win7|win10|win98]
  import-bottle NAME PREFIX    add an existing Wine prefix (as a symlink)
  make-launcher BOTTLE FILE [LABEL]   make a double-clickable app for a program
  open-c BOTTLE | stop BOTTLE | logs
  wine-path | set-wine DIR | debug | set-debug 0|1
EOF
        ;;
esac
