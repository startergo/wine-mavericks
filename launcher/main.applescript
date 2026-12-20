-- Wine Mavericks: a double-click front end for Wine on OS X 10.9.
-- Double-click the app for the menu, or drop .exe/.msi/.bat/.lnk files on it
-- (or pick it in Finder's "Open With") to run them.
-- The work is done by winelauncher.sh in the app's Resources folder.

property appTitle : "Wine Mavericks"

on run
	if not setUp() then return
	mainMenu()
end run

on open theItems
	if not setUp() then return
	set bottle to chooseBottle("Run in which bottle?")
	if bottle is false then return
	repeat with anItem in theItems
		set p to POSIX path of anItem
		if p does not end with "/" then
			try
				sh("run " & quoted form of bottle & " " & quoted form of p)
				if p does not end with ".msi" and p does not end with ".MSI" then offerLauncher(bottle, p, stripExt(fileName(p)))
			on error errText number errNum
				if errNum is not -128 then display alert "Could not start " & p message errText
			end try
		end if
	end repeat
end open

-- Helpers ---------------------------------------------------------------

on sh(args)
	set tool to quoted form of (POSIX path of (path to resource "winelauncher.sh"))
	with timeout of 1800 seconds
		return do shell script tool & " " & args
	end timeout
end sh

on splitLines(t)
	if t is "" then return {}
	return paragraphs of t
end splitLines

on fileName(p)
	set AppleScript's text item delimiters to "/"
	set n to last text item of p
	set AppleScript's text item delimiters to ""
	return n
end fileName

on stripExt(n)
	set AppleScript's text item delimiters to "."
	set parts to text items of n
	if (count of parts) > 1 then set n to (items 1 thru -2 of parts) as text
	set AppleScript's text item delimiters to ""
	return n
end stripExt

-- Make sure Wine and at least one bottle exist. Returns false to give up.
on setUp()
	try
		sh("wine-path")
	on error
		display dialog "Wine Mavericks needs a Wine build to run programs." & return & return & "Choose the Wine folder (the one with bin/wine inside, for example wine-p20)." with title appTitle buttons {"Quit", "Choose..."} default button 2 cancel button 1 with icon note
		try
			set d to POSIX path of (choose folder with prompt "Choose the Wine folder (it contains bin/wine):")
			if d ends with "/" and d is not "/" then set d to text 1 thru -2 of d
			sh("set-wine " & quoted form of d)
		on error errText number errNum
			if errNum is not -128 then display alert "That folder can't be used" message errText
			return false
		end try
	end try
	if splitLines(sh("bottles")) is {} then
		set r to button returned of (display dialog "There are no bottles yet. A bottle is a separate Windows setup (its own C: drive and settings)." with title appTitle buttons {"Quit", "Add Existing...", "New Bottle..."} default button 3 cancel button 1 with icon note)
		if r is "New Bottle..." then
			if newBottle() is false then return false
		else
			if importBottle() is false then return false
		end if
	end if
	return true
end setUp

on chooseBottle(promptText)
	set names to splitLines(sh("bottles"))
	if (count of names) is 1 then return item 1 of names
	set def to sh("default-bottle")
	if def is "" or names does not contain def then set def to item 1 of names
	set picked to choose from list names with title appTitle with prompt promptText default items {def} OK button name "Choose"
	if picked is false then return false
	return item 1 of picked
end chooseBottle

-- Menus -----------------------------------------------------------------

on mainMenu()
	set itemRun to "Run a Windows program (.exe, .msi)..."
	set itemInstalled to "Open an installed program..."
	set itemNew to "New bottle..."
	set itemTools to "Bottle tools (settings, C: drive, registry)..."
	set itemSettings to "Wine Mavericks settings..."
	repeat
		set picked to choose from list {itemRun, itemInstalled, itemNew, itemTools, itemSettings} with title appTitle with prompt "What would you like to do?" default items {itemInstalled} OK button name "Go" cancel button name "Quit"
		if picked is false then return
		set picked to item 1 of picked
		try
			if picked is itemRun then
				runProgram()
			else if picked is itemInstalled then
				openInstalled()
			else if picked is itemNew then
				newBottle()
			else if picked is itemTools then
				bottleTools()
			else if picked is itemSettings then
				settingsMenu()
			end if
		on error errText number errNum
			if errNum is not -128 then display alert "Something went wrong" message errText
		end try
	end repeat
end mainMenu

on runProgram()
	set f to POSIX path of (choose file with prompt "Choose a Windows program or installer:")
	set bottle to chooseBottle("Run " & fileName(f) & " in which bottle?")
	if bottle is false then return
	sh("run " & quoted form of bottle & " " & quoted form of f)
	if f does not end with ".msi" then offerLauncher(bottle, f, stripExt(fileName(f)))
end runProgram

on openInstalled()
	set bottle to chooseBottle("Show the programs of which bottle?")
	if bottle is false then return
	set entries to splitLines(sh("programs " & quoted form of bottle))
	if entries is {} then
		display dialog "No installed programs were found in \"" & bottle & "\"." & return & return & "Use \"Run a Windows program\" to run an installer or an .exe." with title appTitle buttons {"OK"} default button 1
		return
	end if
	set labels to {}
	set AppleScript's text item delimiters to tab
	repeat with e in entries
		set end of labels to text item 1 of e
	end repeat
	set AppleScript's text item delimiters to ""
	set picked to choose from list labels with title appTitle with prompt "Programs in " & bottle & ":" OK button name "Open"
	if picked is false then return
	set label to item 1 of picked
	repeat with i from 1 to count of labels
		if item i of labels is label then
			set AppleScript's text item delimiters to tab
			set target to text item 2 of (item i of entries)
			set AppleScript's text item delimiters to ""
			exit repeat
		end if
	end repeat
	sh("run " & quoted form of bottle & " " & quoted form of target)
	offerLauncher(bottle, target, label)
end openInstalled

on offerLauncher(bottle, f, label)
	set r to button returned of (display dialog "Starting " & label & "..." & return & return & "Make a Mac app for it, so next time you can just double-click it (or keep it in the Dock)?" with title appTitle buttons {"No Thanks", "Make App..."} default button 1 giving up after 20)
	if r is not "Make App..." then return
	set label to text returned of (display dialog "Name of the app:" default answer label with title appTitle buttons {"Cancel", "Make App"} default button 2 cancel button 1)
	set existing to sh("launcher-path " & quoted form of label)
	set alreadyThere to true
	try
		do shell script "test -e " & quoted form of existing
	on error
		set alreadyThere to false
	end try
	if alreadyThere then
		display dialog "There is already an app called \"" & label & "\" in Wine Programs. Replace it?" with title appTitle buttons {"Cancel", "Replace"} default button 1 cancel button 1 with icon caution
	end if
	set app_path to sh("make-launcher " & quoted form of bottle & " " & quoted form of f & " " & quoted form of label)
	tell application "Finder"
		reveal (POSIX file app_path as alias)
		activate
	end tell
end offerLauncher

on newBottle()
	try
		set n to text returned of (display dialog "Name of the new bottle:" default answer "Windows XP" with title appTitle buttons {"Cancel", "Next"} default button 2 cancel button 1)
		set vers to {"Windows XP", "Windows 7", "Windows 10", "Windows 98", "Windows 2000"}
		set codes to {"winxp", "win7", "win10", "win98", "win2k"}
		set v to choose from list vers with title appTitle with prompt "Which Windows version should programs in \"" & n & "\" see?" default items {"Windows XP"} OK button name "Create"
		if v is false then return false
		set v to item 1 of v
		repeat with i from 1 to count of vers
			if item i of vers is v then set code to item i of codes
		end repeat
		display notification "Setting up \"" & n & "\". This takes a minute..." with title appTitle
		set made to sh("new-bottle " & quoted form of n & " " & code)
		display dialog "The bottle \"" & made & "\" is ready." & return & return & "Next, run a program's installer in it with \"Run a Windows program\"." with title appTitle buttons {"OK"} default button 1
		return true
	on error errText number errNum
		if errNum is not -128 then display alert "The bottle could not be created" message errText
		return false
	end try
end newBottle

on importBottle()
	try
		set d to POSIX path of (choose folder with prompt "Choose an existing Wine prefix (a folder with drive_c and system.reg inside):")
		if d ends with "/" then set d to text 1 thru -2 of d
		set n to text returned of (display dialog "Name for this bottle:" default answer fileName(d) with title appTitle buttons {"Cancel", "Add"} default button 2 cancel button 1)
		sh("import-bottle " & quoted form of n & " " & quoted form of d)
		return true
	on error errText number errNum
		if errNum is not -128 then display alert "The bottle could not be added" message errText
		return false
	end try
end importBottle

on bottleTools()
	set bottle to chooseBottle("Which bottle?")
	if bottle is false then return
	set tools to {"Wine configuration (Windows version, graphics, drives)", "Control Panel", "Registry Editor", "Task Manager", "Windows file manager", "Command prompt", "Show the C: drive in Finder", "Use this bottle by default", "Stop every program in this bottle"}
	set picked to choose from list tools with title appTitle with prompt "Bottle \"" & bottle & "\":" OK button name "Go"
	if picked is false then return
	set t to item 1 of picked
	set q to quoted form of bottle
	if t is item 1 of tools then
		sh("tool " & q & " winecfg")
	else if t is item 2 of tools then
		sh("tool " & q & " control")
	else if t is item 3 of tools then
		sh("tool " & q & " regedit")
	else if t is item 4 of tools then
		sh("tool " & q & " taskmgr")
	else if t is item 5 of tools then
		sh("tool " & q & " winefile")
	else if t is item 6 of tools then
		sh("tool " & q & " cmd")
	else if t is item 7 of tools then
		sh("open-c " & q)
	else if t is item 8 of tools then
		sh("set-default " & q)
		display notification "\"" & bottle & "\" is now the default bottle." with title appTitle
	else if t is item 9 of tools then
		display dialog "Close every Windows program running in \"" & bottle & "\"? Unsaved work in them is lost." with title appTitle buttons {"Cancel", "Stop Them"} default button 1 cancel button 1 with icon caution
		sh("stop " & q)
	end if
end bottleTools

on settingsMenu()
	if sh("debug") is "1" then
		set dbg to "Turn off detailed Wine logs (faster)"
	else
		set dbg to "Turn on detailed Wine logs (for troubleshooting)"
	end if
	set opts to {"Add an existing Wine prefix as a bottle...", "Choose the Wine folder...", dbg, "Show program logs", "Show my program apps"}
	set picked to choose from list opts with title appTitle with prompt "Wine Mavericks uses Wine from:" & return & sh("wine-path") OK button name "Go"
	if picked is false then return
	set t to item 1 of picked
	if t is item 1 of opts then
		importBottle()
	else if t is item 2 of opts then
		set d to POSIX path of (choose folder with prompt "Choose the Wine folder (it contains bin/wine):")
		if d ends with "/" then set d to text 1 thru -2 of d
		sh("set-wine " & quoted form of d)
	else if t is dbg then
		if sh("debug") is "1" then
			sh("set-debug 0")
		else
			sh("set-debug 1")
		end if
	else if t is item 4 of opts then
		sh("logs")
	else if t is item 5 of opts then
		set d to sh("launcher-dir")
		tell application "Finder"
			open (POSIX file d as alias)
			activate
		end tell
	end if
end settingsMenu
