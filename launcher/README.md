# Wine Mavericks.app

A double-click front end for the Wine builds in this repository, in the spirit of
CrossOver, that runs on OS X 10.9.

- **Double-click the app** for a menu: run a Windows program or installer, open a
  program installed in a bottle, make a new bottle, or open a bottle's tools
  (winecfg, Control Panel, Registry Editor, Task Manager, file manager, command
  prompt, C: drive in Finder).
- **Drop `.exe`, `.msi`, `.bat` or `.lnk` files on the app**, or pick it in Finder's
  *Open With* menu, to run them. To make `.exe` files always open with it, use
  Finder's *Get Info > Open with > Change All*.
- **Program apps.** After starting a program, the app offers to make a small Mac app
  for it in `~/Applications/Wine Programs`. Double-click that app (or keep it in the
  Dock) to start the program straight away in the right bottle.

A bottle is a Wine prefix: its own C: drive, registry and Windows version. Bottles
live in `~/Library/Application Support/Wine Mavericks/Bottles`, either as folders
made by the app or as links to existing prefixes added with *Add an existing Wine
prefix*. Program output goes to `~/Library/Logs/Wine Mavericks/<program>.log`;
turn on detailed Wine logs in the settings menu when something goes wrong.

## Building

Build it on the Mac that will run it (osacompile makes the applet with the
system's own AppleScript runner):

```sh
./build-app.sh -o /Applications                      # uses a Wine folder you pick on first run
./build-app.sh -o /Applications -w ~/wine-p20        # bundles that Wine inside the app
./build-app.sh -o /Applications -w wine-11.23-mavericks-i386.tar.xz
```

With `-w` the app is self-contained (about 900 MB) and ignores the Wine folder
setting. Without it, choose the Wine folder (the one with `bin/wine`) when the app
first starts, or later in its settings menu.

## Files

- `main.applescript`: the menus and dialogs.
- `winelauncher.sh`: does the work; also usable from Terminal
  (`"Wine Mavericks.app/Contents/Resources/winelauncher.sh" help`).
- `build-app.sh`: makes the app bundle.
- `WineMavericks.icns`: the app icon.
