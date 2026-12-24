#!/bin/bash

set -u

action="${1:-}"
label="${KIMI_WEB_LAUNCH_LABEL:-com.kimi.web.terminal}"
domain="${KIMI_WEB_LAUNCH_DOMAIN:-gui/$(id -u)}"
launchctl="${KIMI_WEB_LAUNCHCTL:-/bin/launchctl}"
config_path="${KIMI_WEB_AUTOSTART_CONFIG:-$HOME/Library/Application Support/KimiWeb/autostart.plist}"
agent_path="${KIMI_WEB_LAUNCHAGENT_PLIST:-$HOME/Library/LaunchAgents/$label.plist}"
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
launcher_path="$script_dir/login-bootstrap.applescript"
temporary_agent=""
previous_agent_backup=""
previous_config_backup=""
previous_loaded=0

cleanup() {
	if [[ -n "$temporary_agent" ]]; then /bin/rm -f "$temporary_agent"; fi
	if [[ -n "$previous_agent_backup" ]]; then /bin/rm -f "$previous_agent_backup"; fi
	if [[ -n "$previous_config_backup" ]]; then /bin/rm -f "$previous_config_backup"; fi
}
trap cleanup EXIT

backup_previous() {
	if "$launchctl" print "$domain/$label" >/dev/null 2>&1; then previous_loaded=1; fi
	if [[ -f "$agent_path" ]]; then
		previous_agent_backup="$(/usr/bin/mktemp)" || return 1
		/bin/cp "$agent_path" "$previous_agent_backup" || return 1
	fi
	if [[ -f "$config_path" ]]; then
		previous_config_backup="$(/usr/bin/mktemp)" || return 1
		/bin/cp "$config_path" "$previous_config_backup" || return 1
	fi
	return 0
}

restore_previous() {
	local restore_status=0
	if [[ -n "$previous_agent_backup" ]]; then
		/bin/cp "$previous_agent_backup" "$agent_path" >/dev/null 2>&1 || restore_status=1
	else
		/bin/rm -f "$agent_path"
	fi
	if [[ -n "$previous_config_backup" ]]; then
		/bin/cp "$previous_config_backup" "$config_path" >/dev/null 2>&1 || restore_status=1
	else
		/bin/rm -f "$config_path"
	fi
	if ((previous_loaded == 1)); then
		if [[ -f "$agent_path" ]]; then
			if ! "$launchctl" bootstrap "$domain" "$agent_path" >/dev/null 2>&1; then
				if ! "$launchctl" print "$domain/$label" >/dev/null 2>&1; then restore_status=1; fi
			fi
			if ! wait_until_loaded; then restore_status=1; fi
		fi
	else
		"$launchctl" bootout "$domain/$label" >/dev/null 2>&1 || true
		if ! wait_until_unloaded; then restore_status=1; fi
	fi
	return "$restore_status"
}

write_enabled() {
	local enabled="$1"
	local directory
	local temporary
	directory="$(/usr/bin/dirname "$config_path")"
	/bin/mkdir -p "$directory" || return 1
	temporary="$(/usr/bin/mktemp "$directory/.autostart.XXXXXX")" || return 1
	/bin/cat >"$temporary" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>Enabled</key><$enabled/></dict></plist>
EOF
	/usr/bin/plutil -lint "$temporary" >/dev/null || return 1
	/bin/mv -f "$temporary" "$config_path"
}

configured_enabled() {
	if [[ ! -f "$config_path" ]]; then return 0; fi
	local value
	value="$(/usr/libexec/PlistBuddy -c 'Print :Enabled' "$config_path" 2>/dev/null)" || return 0
	[[ "$value" == true ]]
}

wait_until_unloaded() {
	local attempt
	for ((attempt = 0; attempt < 25; attempt++)); do
		if ! "$launchctl" print "$domain/$label" >/dev/null 2>&1; then return 0; fi
		/bin/sleep 0.2
	done
	return 1
}

wait_until_loaded() {
	local attempt
	for ((attempt = 0; attempt < 25; attempt++)); do
		if "$launchctl" print "$domain/$label" >/dev/null 2>&1; then return 0; fi
		/bin/sleep 0.2
	done
	return 1
}

write_launch_agent() {
	/usr/bin/plutil -lint "$1" >/dev/null
}

enable_autostart() {
	local directory escaped_launcher
	directory="$(/usr/bin/dirname "$agent_path")"
	/bin/mkdir -p "$directory" || return 1
	backup_previous || return 1
	temporary_agent="$(/usr/bin/mktemp "$directory/.com.kimi.web.terminal.XXXXXX")" || return 1
	escaped_launcher="${launcher_path//&/&amp;}"
	escaped_launcher="${escaped_launcher//</&lt;}"
	escaped_launcher="${escaped_launcher//>/&gt;}"
	/bin/cat >"$temporary_agent" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$label</string>
<key>ProgramArguments</key><array><string>/usr/bin/osascript</string><string>$escaped_launcher</string></array>
<key>RunAtLoad</key><true/>
</dict></plist>
EOF
	write_launch_agent "$temporary_agent" || return 1
	/bin/chmod 644 "$temporary_agent" || return 1
	/bin/mv -f "$temporary_agent" "$agent_path" || return 1
	temporary_agent=""
	if ! "$launchctl" bootstrap "$domain" "$agent_path" >/dev/null 2>&1; then
		if ! "$launchctl" print "$domain/$label" >/dev/null 2>&1; then
			restore_previous
			return 1
		fi
	fi
	if ! wait_until_loaded; then
		"$launchctl" bootout "$domain/$label" >/dev/null 2>&1 || true
		restore_previous
		return 1
	fi
	if ! write_enabled true; then
		"$launchctl" bootout "$domain/$label" >/dev/null 2>&1 || true
		restore_previous
		return 1
	fi
	printf 'Autostart enabled.\n'
}

disable_autostart() {
	backup_previous || return 1
	"$launchctl" bootout "$domain/$label" >/dev/null 2>&1 || true
	if ! wait_until_unloaded; then
		restore_previous
		return 1
	fi
	if ! /bin/rm -f "$agent_path"; then
		restore_previous
		return 1
	fi
	if ! write_enabled false; then
		restore_previous
		return 1
	fi
	printf 'Autostart disabled; the current service was not stopped.\n'
}

case "$action" in
	enable) enable_autostart ;;
	disable) disable_autostart ;;
	status)
		if configured_enabled && [[ -f "$agent_path" ]]; then
			printf 'enabled\n'
		else
			printf 'disabled\n'
			exit 1
		fi
		;;
	*)
		printf 'Usage: %s enable|disable|status\n' "$0" >&2
		exit 64
		;;
esac
