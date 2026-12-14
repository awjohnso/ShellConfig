#!/bin/zsh
# set -x

# -----------------------------------------------------------------------
#         Written by: William Smith
#         Partner Program Manager
#         Jamf
#         bill@talkingmoose.net
#         https://gist.github.com/talkingmoose/15f055885b51cc8cb0bc7aad021acead
#
#         Originally posted: May 22, 2022
#         Updated: May 27, 2022
#         Purpose: Display useful computer information when logging in to a new
#         Terminal window.
#         Except where otherwise noted, this work is licensed under
#         http://creativecommons.org/licenses/by/4.0/
#         "Caps Lock: Preventing login since 1980."
#
#         Modified: refactored into functions (no leaked variables), slow
#         system_profiler calls run in parallel, data-driven layout.
#
#         INSTRUCTIONS
#         1) Create or edit the .zlogin file at the root of your home directory.
#         2) Paste this entire script into the editor and save.
#         3) The script runs every time a new Terminal window opens.
# -----------------------------------------------------------------------

# Only run for interactive shells attached to a terminal
[[ -o interactive && -t 1 ]] || return 0

zmodload zsh/datetime    # provides EPOCHSECONDS and strftime

# ---------------------------------------------------------------------
# Helpers. These use zsh dynamic scoping: they read/write variables that
# login_banner declares "local". All are removed at the end of this file.
# ---------------------------------------------------------------------

# Print the ASCII art. Quoted heredocs mean no escaping of \ or `
_lb_art() {
	print -rn -- "${_white}"
	/bin/cat <<'EOF'
   __  __                                  _   ____
  |  \/  | __ _ _ __   __ _  __ _  ___  __| | | __ ) _   _ _
  | |\/| |/ _` | '_ \ / _` |/ _` |/ _ \/ _` | |  _ \| | | (_)
  | |  | | (_| | | | | (_| | (_| |  __| (_| | | |_) | |_| |_
  |_|  |_|\__,_|_| |_|\__,_|\__, |\___|\__,_| |____/ \__, (_)
                            |___/                    |___/
EOF
	print -rn -- "${___red}"
	/bin/cat <<'EOF'
        ____  ____  _   _      __  ____       ___ _____
       / ___|| __ )| | | |    / / |  _ \  ___|_ _|_   _|
       \___ \|  _ \| | | |   / /  | | | |/ _ \| |  | |
        ___) | |_) | |_| |  / /   | |_| | (_) | |  | |
       |____/|____/ \___/  /_/    |____/ \___|___| |_|
EOF
}

# Look up a field in the hardware profile: _lb_hw 'Model Name'
_lb_hw() {
	/usr/bin/awk -F': +' -v k="$1" '$0 ~ "^[[:space:]]*" k { print $2; exit }' <<< "${hardwareData}"
}

# Print an app's version, or NOT INSTALLED: _lb_appver /path/to/Info.plist
_lb_appver() {
	[[ -e $1 ]] || { print -r -- 'NOT INSTALLED'; return; }
	/usr/bin/defaults read "$1" CFBundleShortVersionString 2>/dev/null || print -r -- 'N/A'
}

# Read the MDM install date from a saved system_profiler JSON file and set
# mdm_enroll / mdm_expire in the caller. Returns 1 if anything is missing.
_lb_mdm_dates() {
	emulate -L zsh

	local fmt='%A, %B %e, %Y at %H:%M:%S %z'
	local ifmt='%Y-%m-%d %H:%M:%S %z'
	local re='\(([^)]+)\)'
	local start_date utc_part enrolled expires expires_utc

	start_date=$( /usr/bin/jq -r 'first(.SPConfigurationProfileDataType[]
		| select(._name == "spconfigprofile_section_deviceconfigprofiles")
		| (._items // [])[]
		| select(._name == "MDM Profile")
		| .spconfigprofile_install_date) // empty' "$1" 2>/dev/null )

	[[ ${start_date} =~ ${re} ]] || return 1
	utc_part=${match[1]}

	enrolled=$(    /bin/date -j -f "${ifmt}" "${utc_part}" "+${fmt}" ) || return 1
	expires=$(     /bin/date -j -v+2y -f "${ifmt}" "${utc_part}" "+${fmt}" ) || return 1
	expires_utc=$( TZ=UTC /bin/date -j -v+2y -f "${ifmt}" "${utc_part}" '+%Y-%m-%d %H:%M:%S %z' ) || return 1

	# %e pads single-digit days with a space; collapse the double space
	mdm_enroll="${enrolled//  / } (${utc_part})"
	mdm_expire="${expires//  / } (${expires_utc})"
}

# ---------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------
login_banner() {
	emulate -L zsh
	setopt no_monitor no_notify    # no "[1] 12345" job messages

	# Terminal colors
	local _white=$'\e[39m' __blue=$'\e[38;5;4m' _green=$'\e[38;5;120m'
	local orange=$'\e[38;5;172m' purple=$'\e[38;5;90m' ___red=$'\e[38;5;196m' yellow=$'\e[38;5;221m'

	local tmp
	tmp=$( /usr/bin/mktemp -d ) || return 1

	# The two slow system_profiler calls run in parallel
	local -a pids
	/usr/sbin/system_profiler SPHardwareDataType > "${tmp}/hw" 2>/dev/null &
	pids+=( $! )
	/usr/sbin/system_profiler -detailLevel mini SPConfigurationProfileDataType -json > "${tmp}/mdm" 2>/dev/null &
	pids+=( $! )

	# ...while the quick lookups happen meanwhile
	local myLogin myOS myFV myUptime myToday
	local JamfConnectLogin JamfConnect JamfSelfService JamfProtect
	local BatteryCycle BatteryCharge BatteryPercent=N/A
	local CachedOS install_by what_os
	local nudge_plist='/Library/Managed Preferences/com.github.macadmins.Nudge.plist'
	local -a cached

#	myLogin=$( /usr/bin/id -un )
	myLogin=$( /usr/sbin/scutil <<< "show State:/Users/ConsoleUser" | /usr/bin/awk '/Name :/ && ! /loginwindow/ { print $3 }' )
	myOS="$( /usr/bin/sw_vers -productName ) $( /usr/bin/sw_vers -productVersion ) $( /usr/bin/sw_vers -buildVersion )"
	myFV=$( /usr/bin/fdesetup status 2>/dev/null | /usr/bin/awk 'NR==1 { gsub(/\./, "", $3); print $3 }' )
	myUptime=$( /usr/bin/uptime 2>/dev/null | /usr/bin/awk -F '(up |, [0-9]+ users?)' '{ print $2 }' )

	JamfConnectLogin=$( _lb_appver '/Library/Application Support/JamfConnect/JCDaemon.app/Contents/Info.plist' )
	JamfConnect=$(      _lb_appver '/Applications/Self Service+.app/Contents/MacOS/Jamf Connect.app/Contents/Info.plist' )
	JamfSelfService=$(  _lb_appver '/Applications/Self Service+.app/Contents/Info.plist' )
	JamfProtect=$(      _lb_appver '/Applications/JamfProtect.app/Contents/Info.plist' )

	BatteryCycle=$( /usr/sbin/ioreg -rn AppleSmartBattery 2>/dev/null | /usr/bin/awk -F'= ' '/"CycleCount" =/ { print $2; exit }' )
	BatteryCycle=${BatteryCycle:-N/A}
	BatteryCharge=$( /usr/bin/pmset -g batt 2>/dev/null | /usr/bin/awk '/%/ { gsub(/[%;]/, "", $3); print $3; exit }' )
	[[ -n ${BatteryCharge} ]] && BatteryPercent="${BatteryCharge}%"

	cached=( /Library/Management/erase-install/InstallAssistant-*(N:t) )
	CachedOS=${(j:, :)cached}
	CachedOS=${CachedOS:-N/A}

	install_by=$( /usr/libexec/PlistBuddy -c 'Print :osVersionRequirements:0:requiredInstallationDate' "${nudge_plist}" 2>/dev/null )
	install_by=${install_by/T/ }
	install_by=${install_by:-N/A}
	what_os=$( /usr/libexec/PlistBuddy -c 'Print :osVersionRequirements:0:requiredMinimumOSVersion' "${nudge_plist}" 2>/dev/null )
	what_os=${what_os:-N/A}

	strftime -s myToday '%A, %B %d, %Y' ${EPOCHSECONDS}

	# Collect the parallel results
	wait ${pids}
	local hardwareData
	hardwareData=$(<"${tmp}/hw")

	local myModel myModelID mySerialNumber myMemory myChip myActivationLock
	myModel=$( _lb_hw 'Model Name' )
	myModelID=$( _lb_hw 'Model Identifier' )
	mySerialNumber=$( _lb_hw 'Serial Number' )
	myMemory=$( _lb_hw 'Memory' )
	myChip=$( _lb_hw 'Chip' )
	myChip=${myChip:-$( _lb_hw 'Processor Name' )}
	myActivationLock=$( _lb_hw 'Activation Lock' )

	local mdm_enroll=N/A mdm_expire=N/A
	_lb_mdm_dates "${tmp}/mdm"

	/bin/rm -rf "${tmp}"

	# -----------------------------------------------------------------
	# Output
	# -----------------------------------------------------------------
	print ""
	_lb_art
	print ""

	# Apple logo (left column): colour letter per line, text padded to 38 wide
	local -A clr=( g ${_green} y ${yellow} o ${orange} r ${___red} p ${purple} b ${__blue} )
	local logo_colors=ggggggyyoorrppbbb
	local -a logo=(
		"                        'c."
		"                     ,xNMM."
		"                   .0MMMMo"
		"                   0MMM0,"
		"         .;loddo:' loolloddol;."
		"       cKMMMMMMMMMMNWMMMMMMMMMM0:"
		"     .KMMMMMMMMMMMMMMMMMMMMMMMMWd."
		"     ;XMMMMMMMMMMMMMMMMMMMMMMMX."
		"     ;MMMMMMMMMMMMMMMMMMMMMMMM:"
		"     :MMMMMMMMMMMMMMMMMMMMMMMM:"
		"     .MMMMMMMMMMMMMMMMMMMMMMMMX."
		"      kMMMMMMMMMMMMMMMMMMMMMMMMWd."
		"      .XMMMMMMMMMMMMMMMMMMMMMMMMMMk"
		"       .XMMMMMMMMMMMMMMMMMMMMMMMMK."
		"         kMMMMMMMMMMMMMMMMMMMMMMd."
		"          ;KMMMMMMMWXXWMMMMMMMMk."
		"            .cooc,.    .,coo:."
	)

	# Info (right column): "label|value". A label of --- draws the divider.
	local -a rows=(
		"Logged in as|${myLogin}"
		'---|'
		"Operating System|${myOS}"
		"Computer Name|$( /bin/hostname )"
		"Model Name|${myModel}"
		"Model Identifier|${myModelID}"
		"Serial Number|${mySerialNumber}"
		"Memory|${myMemory}"
		"Chip|${myChip}"
		"FileVault is|${myFV}"
		"Activation Lock Status|${myActivationLock}"
		"Uptime|${myUptime}"
		"Battery Cycle Count|${BatteryCycle}"
		"Battery Charge|${BatteryPercent}"
		"Shell|${SHELL}"
		"Jamf Connect Login|${JamfConnectLogin}"
		"Jamf Connect|${JamfConnect}"
		"Jamf Self Service+|${JamfSelfService}"
		"Jamf Protect|${JamfProtect}"
		"Cached OS|${CachedOS}"
		"Required OS|${what_os}"
		"Install by Date|${install_by}"
		"MDM Enroll Date|${mdm_enroll}"
		"MDM Expire Date|${mdm_expire}"
		"Today is|${myToday}"
		"Epoch|${EPOCHSECONDS}"
	)

	local blank dashes left label value i
	printf -v blank '%38s' ''
	printf -v dashes '%44s' ''
	dashes=${dashes// /-}

	for (( i = 1; i <= ${#rows}; i++ )); do
		if (( i <= ${#logo} )); then
			left="${clr[${logo_colors[i]}]}${(r:38:)logo[i]}"
		else
			left="${__blue}${blank}"
		fi
		label=${rows[i]%%|*}
		value=${rows[i]#*|}
		if [[ ${label} == --- ]]; then
			print -r -- "${left}${_white} ${dashes}"
		else
			print -r -- "${left}${_white}${(l:23:)label}: ${___red}${value}"
		fi
	done
	print ""

	# Command reference: "name|description" or "name|description|example"
	local -a helps=(
		"app_info|Show ${orange}Code Requirement${__blue}, ${orange}Team ID${__blue}, and ${orange}Bundle ID${__blue}.|app_info /Applications/Google\ Chrome.app"
		'bootTime [#]|Show boot times for the past X days.|bootTime 15'
		'closeman|Closes windows and tabs that contain Man Page.'
		'dq|Removes the quarantine bit.|dq /Applications/My\ App.app'
		"idleTime|Show how long the system has been idle and who's logged in."
		'ilog|Stream the install log.'
		'installedProfiles|Lists the installed profiles on THIS computer.'
		'installer|Installs a pkg with root privileges to the root drive.|installer /path/to/Pkg.pkg'
		'inventory|Update the Jamf inventory.'
		'JamfAppLog|Stream the Jamf App installer log.'
		'JamfAppPastLog [#]|Show the Jamf App installer log for the past X days. Specify the number of days.'
		'jlog|Stream the Jamf log.'
		# 'LoadDaemon [Launch Item]|Loads or unloads the LaunchAgent or LaunchDaemon. Root authentication is required.|LoadDaemon network'
		'nudgeLog|Stream the Nudge log.'
		'nudgePastLog [#]|Show the Nudge log for the past X days. Specify the number of days.|nudgePastLog 15'
		'policy|Run any available Jamf policies.'
		'preman|Opens a man page as a PDF in Preview.app.|preman ls'
		'rhost|Removes the IP or DNS from ~/.ssh/known_hosts|rhost 123.456.789.001'
		'rmUser|Removes the user account|rmUser NetID/EntraID'
		'sshd|Sets up ssh with desktopsupport@ so all you have to do is type the IP/DNS.|sshd 123.456.789.001'
		'sshs|Sets up ssh with admin@ so all you have to do is type the IP/DNS.|sshs fam01.sinc.stonybrook.edu'
		'UpdateOS|Tries to update the OS to latest installed OS.'
		'UpdateOS -w|Tries to wipe the computer to the latest installed OS.'
		'xmanpage|Opens a man page in a new terminal window.|xmanpage chown'
	)

	local row name rest desc ex
	for row in "${helps[@]}"; do
		name=${row%%|*}
		rest=${row#*|}
		desc=${rest%%|*}
		ex=
		[[ ${rest} == *'|'* ]] && ex=${rest#*|}
		print -r -- "${___red}${(l:18:)name}: ${__blue}${desc}${ex:+ ${purple}Example: ${orange}${ex}}"
	done

	print -r -- "${_white}"
}

login_banner
unfunction login_banner _lb_art _lb_hw _lb_appver _lb_mdm_dates 2>/dev/null

# idleTime is defined elsewhere (e.g. .zshrc); skip quietly if it isn't
(( $+functions[idleTime] )) && idleTime

