on environmentValue(variableName)
	try
		return system attribute variableName
	on error
		return ""
	end try
end environmentValue

on plistValue(keyName, plistPath)
	return do shell script "/usr/libexec/PlistBuddy -c " & quoted form of ("Print :" & keyName) & " " & quoted form of plistPath
end plistValue

on appleScriptQuote(valueText)
	set escapedText to my replaceText("\\", "\\\\", valueText)
	set escapedText to my replaceText("\"", "\\\"", escapedText)
	return "\"" & escapedText & "\""
end appleScriptQuote

on replaceText(searchText, replacementText, sourceText)
	set oldDelimiters to AppleScript's text item delimiters
	set AppleScript's text item delimiters to searchText
	set textItems to text items of sourceText
	set AppleScript's text item delimiters to replacementText
	set replacedText to textItems as text
	set AppleScript's text item delimiters to oldDelimiters
	return replacedText
end replaceText

on fileExists(filePath)
	try
		do shell script "/bin/test -f " & quoted form of filePath
		return true
	on error
		return false
	end try
end fileExists

on cleanupFiles(filePaths)
	set commandText to "/bin/rm -f"
	repeat with filePath in filePaths
		set commandText to commandText & " " & quoted form of (filePath as text)
	end repeat
	try
		do shell script commandText
	end try
end cleanupFiles

on readSelection()
	set homeDirectory to environmentValue("HOME")
	if homeDirectory is "" then set homeDirectory to POSIX path of (path to home folder)
	set selectionPath to environmentValue("KIMI_WEB_TERMINAL_CONFIG")
	if selectionPath is "" then set selectionPath to homeDirectory & "/Library/Application Support/KimiWeb/terminal.plist"
	set modeName to environmentValue("KIMI_WEB_TERMINAL_MODE")
	set appPath to environmentValue("KIMI_WEB_TERMINAL_APP_PATH")
	set bundleIdentifier to environmentValue("KIMI_WEB_TERMINAL_BUNDLE_ID")
	set displayName to environmentValue("KIMI_WEB_TERMINAL_NAME")
	if modeName is "" and my fileExists(selectionPath) then
		try
			set modeName to my plistValue("Mode", selectionPath)
			set appPath to my plistValue("ApplicationPath", selectionPath)
			set bundleIdentifier to my plistValue("BundleIdentifier", selectionPath)
			set displayName to my plistValue("DisplayName", selectionPath)
		on error
			error "Invalid terminal selection plist: " & selectionPath
		end try
	end if
	if modeName is "" then set modeName to "appleTerminal"
	if modeName is not in {"appleTerminal", "iTerm", "warp", "ghostty", "wezterm", "generic"} then error "Unknown terminal mode: " & modeName
	if modeName is "appleTerminal" then
		if appPath is "" then set appPath to "/System/Applications/Utilities/Terminal.app"
		if bundleIdentifier is "" then set bundleIdentifier to "com.apple.Terminal"
		if displayName is "" then set displayName to "Terminal"
	else if modeName is "iTerm" then
		if appPath is "" then set appPath to "/Applications/iTerm.app"
		if bundleIdentifier is "" then set bundleIdentifier to "com.googlecode.iterm2"
		if displayName is "" then set displayName to "iTerm"
	else if modeName is "warp" then
		if appPath is "" then set appPath to "/Applications/Warp.app"
		if bundleIdentifier is "" then set bundleIdentifier to "dev.warp.Warp-Stable"
		if displayName is "" then set displayName to "Warp"
	else if modeName is "ghostty" then
		if appPath is "" then set appPath to "/Applications/Ghostty.app"
		if bundleIdentifier is "" then set bundleIdentifier to "com.mitchellh.ghostty"
		if displayName is "" then set displayName to "Ghostty"
	else if modeName is "wezterm" then
		if appPath is "" then set appPath to "/Applications/WezTerm.app"
		if bundleIdentifier is "" then set bundleIdentifier to "com.github.wez.wezterm"
		if displayName is "" then set displayName to "WezTerm"
	else
		if displayName is "" then set displayName to "所选终端"
	end if
	if appPath is "" or bundleIdentifier is "" then error "Terminal selection is missing an App path or bundle identifier."
	try
		do shell script "/bin/test -d " & quoted form of appPath
	on error
		error displayName & " is not installed at " & appPath
	end try
	return {modeName, appPath, bundleIdentifier, displayName, homeDirectory}
end readSelection

on run arguments
	if (count arguments) is not 4 then error "Usage: terminal-adapter.applescript action command result-path state-dir" number 64
	set actionName to item 1 of arguments
	set terminalCommand to item 2 of arguments
	set resultPath to item 3 of arguments
	set stateDirectory to item 4 of arguments
	if actionName is not in {"start", "stop", "restart", "update", "attach", "login", "autostart-enable", "autostart-disable"} then error "Unknown terminal action: " & actionName number 64
	set terminalChoice to readSelection()
	set modeName to item 1 of terminalChoice
	set appPath to item 2 of terminalChoice
	set bundleIdentifier to item 3 of terminalChoice
	set displayName to item 4 of terminalChoice
	set homeDirectory to item 5 of terminalChoice
	set startedPath to resultPath & ".started"
	set wrapperPath to resultPath & ".command"
	set openBinary to environmentValue("KIMI_WEB_OPEN_BIN")
	if openBinary is "" then set openBinary to "/usr/bin/open"
	set startedTimeout to environmentValue("KIMI_WEB_STARTED_TIMEOUT")
	if startedTimeout is "" then set startedTimeout to "10"
	set actionTimeout to environmentValue("KIMI_WEB_ACTION_TIMEOUT")
	if actionTimeout is "" then
		if actionName is "update" then
			set actionTimeout to "1800"
		else if actionName is "attach" then
			set actionTimeout to "0"
		else
			set actionTimeout to "60"
		end if
	end if

	set warpConfigPath to missing value
	try
		do shell script "/bin/mkdir -p " & quoted form of stateDirectory & " && /bin/chmod 700 " & quoted form of stateDirectory
		try
			do shell script "/usr/bin/find " & quoted form of stateDirectory & " -maxdepth 1 -type f -mtime +1 \\( -name '.result-*' -o -name '*.started' -o -name '*.command' \\) -delete"
		end try

		set wrapperContents to "#!/bin/bash\numask 077\n/usr/bin/printf 'started\\n' > " & quoted form of startedPath & "\n/bin/bash -c " & quoted form of terminalCommand & "\nexit_status=$?\nif [ \"$exit_status\" -ne 0 ]; then\n  /usr/bin/printf '\\n%s command failed; leaving this window open for diagnostics.\\n' " & quoted form of displayName & "\n  exec /bin/bash\nfi\nexit 0\n"
		do shell script "/usr/bin/printf '%s' " & quoted form of wrapperContents & " > " & quoted form of wrapperPath & " && /bin/chmod 700 " & quoted form of wrapperPath

		set newTab to missing value
		set newTTY to missing value
		set newWindowID to missing value
		set newWindowReference to missing value
		set warpConfigPath to missing value
		set paneID to missing value

		with timeout of 60 seconds
			if modeName is "appleTerminal" then
			tell application "Terminal"
				set newTab to do script "/bin/bash " & quoted form of wrapperPath
				set newTTY to tty of newTab
				repeat with candidateWindow in windows
					try
						if tty of selected tab of candidateWindow is newTTY then set newWindowID to id of candidateWindow
					end try
				end repeat
				if newWindowID is missing value then error "Could not identify the Terminal window created for this action."
			end tell
		else if modeName is "iTerm" then
			tell application "iTerm"
				set newWindowReference to create window with default profile
				if newWindowReference is missing value then error "iTerm did not return the created window."
				set newWindowID to id of newWindowReference
				set newTab to current session of newWindowReference
				set newTTY to tty of newTab
				write newTab text ("/bin/bash " & quoted form of wrapperPath)
			end tell
		else if modeName is "warp" then
			set warpDirectory to environmentValue("KIMI_WEB_WARP_CONFIG_DIR")
			if warpDirectory is "" then set warpDirectory to homeDirectory & "/.warp/tab_configs"
			do shell script "/bin/mkdir -p " & quoted form of warpDirectory
			set taskID to do shell script "/usr/bin/uuidgen"
			set configName to "kimicodehelper-" & taskID
			set warpConfigPath to warpDirectory & "/" & configName & ".toml"
			try
				do shell script "/usr/bin/find " & quoted form of warpDirectory & " -maxdepth 1 -type f -mtime +1 -name 'kimicodehelper-*.toml' -delete"
			end try
			set tomlCommand to "exec /bin/bash " & quoted form of wrapperPath
			set escapedCommand to my replaceText("\"", "\\\"", tomlCommand)
			set tomlText to "name = \"KimiCodeHelper " & taskID & "\"\n[[panes]]\nid = \"main\"\ntype = \"terminal\"\ncommands = [\"" & escapedCommand & "\"]\n"
			do shell script "/usr/bin/printf '%s' " & quoted form of tomlText & " > " & quoted form of warpConfigPath & " && /bin/chmod 600 " & quoted form of warpConfigPath
			do shell script quoted form of openBinary & " -a " & quoted form of appPath & " " & quoted form of ("warp://tab_config/" & configName & "?new_window=true")
		else if modeName is "ghostty" then
			set appVersion to do shell script "/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' " & quoted form of (appPath & "/Contents/Info.plist")
			set versionRank to do shell script "/usr/bin/awk -F. '{print ($1 * 1000) + $2}' <<< " & quoted form of appVersion
			if (versionRank as integer) is less than 1003 then error "Ghostty 1.3 or newer is required for native AppleScript support."
			set ghosttyCommand to "/bin/bash " & quoted form of wrapperPath
			set ghosttyScript to "tell application id \"com.mitchellh.ghostty\"\nset cfg to new surface configuration\nset command of cfg to " & my appleScriptQuote(ghosttyCommand) & "\nset newWindow to new window with configuration cfg\nreturn id of newWindow\nend tell"
			set newWindowID to run script ghosttyScript
		else if modeName is "wezterm" then
			set weztermCLI to environmentValue("KIMI_WEB_WEZTERM_CLI")
			if weztermCLI is "" then set weztermCLI to appPath & "/Contents/MacOS/wezterm"
			do shell script "/bin/test -x " & quoted form of weztermCLI
			set muxReady to false
			repeat 50 times
				try
					do shell script quoted form of weztermCLI & " cli list >/dev/null 2>&1"
					set muxReady to true
					exit repeat
				end try
				if not muxReady then
					try
						do shell script quoted form of openBinary & " -a " & quoted form of appPath
					end try
				end if
				delay 0.2
			end repeat
			if not muxReady then error "WezTerm mux did not become available."
			set paneID to do shell script quoted form of weztermCLI & " cli spawn --new-window -- /bin/bash " & quoted form of wrapperPath
			if paneID is "" then error "WezTerm did not return a pane id."
		else
			do shell script quoted form of openBinary & " -a " & quoted form of appPath & " " & quoted form of wrapperPath
		end if

		end timeout

	set started to false
		repeat ((startedTimeout as integer) * 5) times
			if my fileExists(startedPath) then
				set started to true
				exit repeat
			end if
			delay 0.2
		end repeat
		if not started then error displayName & " did not start the command; this terminal may be unsupported or waiting for automation permission."

		set resultStatus to ""
		set remainingLoops to (actionTimeout as integer) * 5
		repeat
			if my fileExists(resultPath) then
				set resultStatus to do shell script "/bin/cat " & quoted form of resultPath
				exit repeat
			end if
			if actionTimeout is not "0" then
				set remainingLoops to remainingLoops - 1
				if remainingLoops is less than 1 then error displayName & " action timed out without writing a result."
			end if
			delay 0.2
		end repeat

		my cleanupFiles({wrapperPath, startedPath, resultPath})
		if warpConfigPath is not missing value then my cleanupFiles({warpConfigPath})
		if resultStatus is "succeeded" then
			if modeName is "appleTerminal" then
				tell application "Terminal"
					try
						if tty of selected tab of window id newWindowID is newTTY then close window id newWindowID
					end try
				end tell
			else if modeName is "iTerm" then
				tell application "iTerm"
					try
						close newWindowReference
					end try
				end tell
			else if modeName is "ghostty" then
				set closeScript to "tell application id \"com.mitchellh.ghostty\" to close window (window id " & (newWindowID as text) & ")"
				try
					run script closeScript
				end try
			end if
			return "succeeded"
		end if
		error displayName & " action failed; inspect " & stateDirectory & " for task state and logs. The diagnostic window is retained."
	on error errorMessage number errorNumber
		try
			my cleanupFiles({wrapperPath, startedPath, resultPath})
		end try
		if warpConfigPath is not missing value then
			try
				my cleanupFiles({warpConfigPath})
			end try
		end if
		error errorMessage number errorNumber
	end try
end run
