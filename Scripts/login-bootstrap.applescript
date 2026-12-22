on environmentValue(variableName)
	try
		return system attribute variableName
	on error
		return ""
	end try
end environmentValue

set launcherPath to POSIX path of (path to me)
set scriptDirectory to do shell script "/usr/bin/dirname " & quoted form of launcherPath
set managerPath to scriptDirectory & "/kimi-web.sh"
set adapterPath to scriptDirectory & "/terminal-adapter.applescript"
set homeDirectory to environmentValue("HOME")
if homeDirectory is "" then set homeDirectory to POSIX path of (path to home folder)
set sessionName to environmentValue("KIMI_WEB_SCREEN_SESSION")
if sessionName is "" then set sessionName to "kimi-web"
set configPath to environmentValue("KIMI_WEB_CONFIG")
if configPath is "" then set configPath to homeDirectory & "/Library/Application Support/KimiWeb/com.kimi.web.plist"
set webURL to environmentValue("KIMI_WEB_URL")
if webURL is "" then set webURL to "http://127.0.0.1:58627/"
set stateDirectory to environmentValue("KIMI_WEB_STATE_DIR")
if stateDirectory is "" then set stateDirectory to homeDirectory & "/Library/Logs/KimiWeb"
set taskID to do shell script "/usr/bin/uuidgen"
set resultPath to stateDirectory & "/.result-login-" & taskID

set shellProgram to "set -u
manager=$1
session=$2
config=$3
url=$4
state_dir=$5
result_file=$6
export KIMI_WEB_SCREEN_SESSION=$session
export KIMI_WEB_CONFIG=$config
export KIMI_WEB_URL=$url
export KIMI_WEB_STATE_DIR=$state_dir
umask 077
/bin/mkdir -p \"$state_dir\"
exec > >(/usr/bin/tee -a \"$state_dir/login.log\") 2>&1
finish_login() {
	local temporary=$result_file.tmp.$$
	/usr/bin/printf '%s\\n' \"$1\" > \"$temporary\" && /bin/mv -f \"$temporary\" \"$result_file\"
	exit \"$2\"
}
/usr/bin/printf '\\n[%s] login start for %s\\n' \"$(/bin/date -u '+%Y-%m-%dT%H:%M:%SZ')\" \"$session\"
\"$manager\" start || finish_login failed 1
ready=0
for attempt in {1..120}; do
	if /usr/bin/screen -S \"$session\" -X select . >/dev/null 2>&1 && /usr/bin/curl --fail --silent --output /dev/null --max-time 1 \"$url\"; then
		ready=1
		break
	fi
	/bin/sleep 0.25
done
if ((ready == 1)); then
	/usr/bin/printf 'Kimi Web login start is ready.\\n'
	finish_login succeeded 0
fi
/usr/bin/printf 'Kimi Web login start failed or did not become ready.\\n' >&2
finish_login failed 1
"
set startCommand to "/bin/bash -c " & quoted form of shellProgram & " login " & quoted form of managerPath & " " & quoted form of sessionName & " " & quoted form of configPath & " " & quoted form of webURL & " " & quoted form of stateDirectory & " " & quoted form of resultPath
set adapterCommand to "/usr/bin/osascript " & quoted form of adapterPath & " login " & quoted form of startCommand & " " & quoted form of resultPath & " " & quoted form of stateDirectory
return do shell script adapterCommand

