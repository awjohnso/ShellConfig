# Author: Andrew W. Johnson
# Version: 2.22
# Date: 2026.03.31
# Organization: Stony Brook University/DoIT
#
# Version: 2.22
# Date: 2026.12.02
#
# Cleaned things up a bit...
#
# Refactored: shared _usage helper, local variables in every function,
# argument checks that work with 2+ arguments, safer password handling in
# UpdateOS, jq-based installedProfiles, simpler idleTime. LoadDaemon is
# unchanged (still needs a rewrite).
#
# Added many functions a list of all shortcuts and functions:
#
#	a: ls: will use the -alF flags.
#	b: installer: will install a pkg to /
#	c: jlog: will stream the Jamf.log using less.
#	d: ilog: will stream the install.log using less.
#	e: inventory: will run Jamf recon.
#	f: policy: will run Jamf policy to check to see if there are any policies ready to go.
#	g: rmUser: removes the user's home directory and any cached data in the local LDAP.
#	h: nudgeLog: Streams the Nudge log live.
#	i: nudgePastLog: Takes number of days in the argument to show the Nudge log from the past.
#	j: JamfAppLog: stream the Jamf App install process.
#	k: JamfAppPastLog: Takes number of days as argument to show the Jamf App installs from the past.
#	l: dq: remove the quarantine bit from the file.
#	m: installedProfiles: Lists the Configuration Profiles installed on this computer.
#	n: UpdateOS: Updates the macOS to the latest minorOS. Uses erase-install.
#	o: UpdateOS -w: Wipe the macOS. Uses erase-install.
#	p: bootTime: displays the times of boot from the unified log. Argument is how far back in days.
#	q: app_info: Displays the TeamID, BundleID, Code Requirements and execution path of the application passed to it as an argument.
# 	r: LoadDaemon: Loads or unloads a LaunchAgent or LaunchDaemon. Argument is partial name up to the full path of the daemon file.
#	s: preman: will open a man page in Preview.app
#	t: xmanpage: will open a man page in a new terminal window.
#	u: closeman: will close all terminals with man pages.
#	v: sshd: Will prepend ssh desktopsupport@ to an IP or DNS name (for staff.)
#	w: sshs: Will prepend ssh admin@ to an IP or DNS name (for SINC.)
#	x: idleTime: Shows how long the system has been idle and who is logged in.
#	y: lockoutStatus: Shows the failed login count and password policy state of a user.
#	z: resetPasswdPolicy: Clears the local password policies.

	# Setup aliases.
alias ls='ls -alF'
alias installer='/usr/bin/sudo /usr/sbin/installer -verbose -target / -pkg '
alias jlog='/usr/bin/less -N +F /var/log/jamf.log'
alias ilog='/usr/bin/less -N +F /var/log/install.log'
alias inventory='/usr/bin/sudo /usr/local/bin/jamf recon'
alias nudgeLog="/usr/bin/sudo /usr/bin/log stream --predicate 'subsystem == \"com.github.macadmins.Nudge\"' --info"
alias JamfAppLog="/usr/bin/sudo /usr/bin/log stream --predicate '(process=\"appstored\") && ((eventMessage contains \"Allowing start\") || (eventMessage contains \"Downloading payload\") || (eventMessage contains \"Beginning installation\") || (eventMessage contains \"Waiting for installation to complete\") || (eventMessage contains \"Completing installation\") || (eventMessage contains \"Beginning final\") || (eventMessage contains \"Finishing with final phase\") || (eventMessage contains \"Removed temporary download folder\"))'"
alias rhost="/usr/bin/ssh-keygen -R "
vers="2.22"

	# Shell prompt configuration
PS1='%B%K{blue}%F{white}[%m %n] %~ %#%f%k%b'

	# ---------------------------------------------------------------------
	# Helpers. These must stay defined: the functions below call them.
	# ---------------------------------------------------------------------

	# Print a usage message: _usage 'name [ argument ]'
_usage() { print -- "\n    Usage: $1\n"; }

	# Print the value of the first "Key=value" line in some text: _kv Key "${text}"
_kv() { /usr/bin/awk -v k="$1" 'index($0, k "=") == 1 { print substr($0, length(k) + 2); exit }' <<< "$2"; }

	# ---------------------------------------------------------------------
	# Functions
	# ---------------------------------------------------------------------

preman() {
	emulate -L zsh
	(( $# )) || { _usage 'preman [ man page ]'; return 1; }
	/usr/bin/mandoc -T pdf "$( /usr/bin/man -w "$@" )" | /usr/bin/open -fa Preview
}

xmanpage() {
	emulate -L zsh
	(( $# )) || { _usage 'xmanpage [ man page ] [ section ]'; return 1; }
	if [[ -z $2 ]]; then
		/usr/bin/open x-man-page://"$1"
	else
		/usr/bin/open x-man-page://"$1"/"$2"
	fi
}

closeman() {
	/usr/bin/osascript -e 'tell application "Terminal" to close (every window where name of current settings of every tab contains "Man Page")'
}

sshd() {
	(( $# )) || { _usage 'sshd [ IP or DNS ]'; return 1; }
	/usr/bin/ssh "desktopsupport@$1" "${@:2}"
}

sshs() {
	(( $# )) || { _usage 'sshs [ IP or DNS ]'; return 1; }
	/usr/bin/ssh "admin@$1" "${@:2}"
}

dq() {
	(( $# )) || { _usage 'dq [ /path/to/file ]'; return 1; }
	/usr/bin/sudo /usr/bin/xattr -d com.apple.quarantine "$@"
}

installedProfiles() {
	/usr/sbin/system_profiler -detailLevel mini SPConfigurationProfileDataType -json 2>/dev/null |
		/usr/bin/jq -r '.SPConfigurationProfileDataType[] | (._items // [])[] | ._name' |
		/usr/bin/sort -f
}

policy() {
		# Kill a waiting Jamf check-in (the random delay) so the policy run starts now.
		# The [j] keeps pkill from matching its own command line.
	/usr/bin/sudo /usr/bin/pkill -9 -f '[j]amf.*randomDelaySeconds 300'
	/usr/bin/sudo /usr/local/bin/jamf policy
	/usr/bin/sudo /usr/local/bin/jamf recon
}

rmUser() {
	(( $# )) || { _usage 'rmUser [ USERNAME ]'; return 1; }
	/usr/bin/sudo /usr/sbin/sysadminctl -deleteUser "$@"
}

nudgePastLog() {
	(( $# )) || { _usage 'nudgePastLog [Number_Of_Days]'; return 1; }
	/usr/bin/sudo /usr/bin/log show --last "${1}d" --predicate 'subsystem == "com.github.macadmins.Nudge"' --style syslog
}

JamfAppPastLog() {
	(( $# )) || { _usage 'JamfAppPastLog [Number_Of_Days]'; return 1; }
	/usr/bin/sudo /usr/bin/log show --last "${1}d" --predicate '(process="appstored") && ((eventMessage contains "Allowing start") || (eventMessage contains "Downloading payload") || (eventMessage contains "Beginning installation") || (eventMessage contains "Waiting for installation to complete") || (eventMessage contains "Completing installation") || (eventMessage contains "Beginning final") || (eventMessage contains "Finishing with final phase") || (eventMessage contains "Removed temporary download folder"))'
		#sudo /usr/bin/log show --last ${@}d --predicate '(process="appstored") && ((eventMessage contains "Allowing start") || (eventMessage contains "Downloading payload"))'
}

bootTime() {
	emulate -L zsh
	(( $# )) || { _usage 'bootTime [ Number_Of_Days ]'; return 1; }
	print -- "\nThis can take some time depending on how far back the request goes.\n"
	/usr/bin/sudo /bin/zsh -c 'print; exec /usr/bin/log show --predicate "eventMessage contains \"system boot\"" --last "$1"' _ "${1}d" |
		/usr/bin/awk '/system boot: / { print $9, $10, $1, $2 }'
}

app_info() {
	emulate -L zsh
	(( $# )) || { _usage 'app_info [ /path/to/application.app ]'; return 1; }
	local app="$*" info req
	info=$( /usr/bin/codesign -dv "${app}" 2>&1 )
	req=$( /usr/bin/codesign -dr - "${app}" 2>&1 )

	print -- "\nCode Requirement:\n"
	/usr/bin/awk -F 'designated => ' '/designated =>/ { print $2; exit }' <<< "${req}"
	print -- "\nTeam ID:"
	_kv TeamIdentifier "${info}"
	print -- "\nBundle ID:"
	_kv Identifier "${info}"
	print -- "\nExecutable:"
	_kv Executable "${info}"
	print -- ""
}

	# ---------------------------------------------------------------------
	# LoadDaemon: UNCHANGED from version 2.22 (to be re-thought).
	# ---------------------------------------------------------------------
function LoadDaemon()
{
		# Needs a rewrite so so not use.
	if [ -z "${@}" ]; then
		/bin/echo ""
		/bin/echo "    Usage: LoadDaemon [ Path to file, or partial name ]"
		/bin/echo ""
	else
		myPlist="${@}"
			# Get: the user that's logged in.
			# The user's home directory, and the ID of the user
		loggedInUser=$( /usr/sbin/scutil <<< "show State:/Users/ConsoleUser" | /usr/bin/awk '/Name :/ && ! /loginwindow/ { print $3 }' )
		homeDir=$( /usr/bin/dscl . read /users/awjohnso NFSHomeDirectory | /usr/bin/awk '{print $2}' )
		myID=$( /usr/bin/id -u ${loggedInUser} )
		myPlist="$( /usr/bin/basename $myPlist )"
		plist=$( /usr/bin/find "/Library/LaunchAgents" "/Library/LaunchDaemons" "${homeDir}/Library/LaunchAgents" -name "*$myPlist*" )

		/bin/echo ""
		if [ -z "${plist}" ]; then
			/bin/echo "No plist file found."
			/bin/echo ""
		else
			OLDIFS=$IFS
				# Change IFS to create newline.
			IFS=$'\n'
			listOfPlist=($(/bin/echo "${plist}"))
				# Change IFS back to it's original state.
			IFS=$OLDIFS
				# Get length of the array.
			arr_length=${#listOfPlist}
				# Initialize a count.
			N=1
				# If we have more than one list them and have the user pick from a list.
			if [ $arr_length -gt 1 ]; then
				/bin/echo "Please select the agent:"
				/bin/echo ""
				for i in $listOfPlist; do
					/bin/echo "    ${N}: ${i}"
					((N++))
				done
					# Decrease N since it ends up plus one from actual number.
				((N--))
					# Initialize a selection response variable and set it to zero.
				mySelection=0
					# While our selection result is true, loop.
				while true; do
						# If our result is not less than 1 or greater then our array length, return true.
					if [[ ( ${mySelection} < 1 ) || ( ${mySelection} > ${N} ) || ( -z ${mySelection} ) ]]; then
						/bin/echo ""
						/bin/echo -n "Enter your choice: "
						read mySelection
					else
							# If we get false. then we have our selection and can exit the while loop.
						break
					fi
				done
				/bin/echo ""
			else
					# If there is only one single selection, then we can set the counter to 1 so we
					# can reference the single element in the listOfPlist array.
				mySelection=${N}
			fi
				# Strip the path and the extension on the plist file so we can find it with launchctl.
			loadedPlist=$( /usr/bin/basename $listOfPlist[$mySelection] | /usr/bin/sed 's/.plist//' )
			/bin/echo "     Job: $loadedPlist"

			# Check to see if the path contains LaunchAgent if so we can determine this is a LaunchAgent
			# and not a LaunchDaemon as they get loaded and unloaded differently.
			if [[ $listOfPlist[$mySelection] = *"LaunchAgent"* ]]; then
				/bin/echo "    Type: LaunchAgent"
				/bin/echo "Location: $listOfPlist[$mySelection]"
				if [ -z ${loggedInUser} ]; then
					/bin/echo "  Status: No console user, can't operate on a LaunchAgent without a user logged in."
				else
						# See if the LaunchAgent is loaded.
					my_Plist_Status=$( /usr/bin/sudo /bin/launchctl print gui/${myID} | /usr/bin/egrep -c ${loadedPlist} )
					if [ ${my_Plist_Status} -ge 1 ]; then
							# If my LaunchAgent is loaded then unload it.
						/bin/echo "  Status: Job is loaded"
						/bin/echo "  Action: Unloading the job"
							# Unload the LaunchAgent.
						/usr/bin/sudo /bin/launchctl bootout gui/${myID}/${loadedPlist}
						unset my_Plist_Status
						# Check to see if it unloaded.
						my_Plist_Status=$( /usr/bin/sudo /bin/launchctl print gui/${myID} | /usr/bin/egrep -c ${loadedPlist} )
						if [ ${my_Plist_Status} -ge 1 ]; then
							/bin/echo "  Result: Job did NOT unload"
						else
							/bin/echo "  Result: Job unloaded"
						fi
						unset my_Plist_Status
					else
							# If the the LaunchAgent is NOT Loaded load it.
						/bin/echo "  Status: Job is NOT loaded"
						/bin/echo "  Status: Loading the job"

							# Load the LaunchAgent
						/usr/bin/sudo /bin/launchctl bootstrap gui/${myID} $listOfPlist[$mySelection]
						unset my_Plist_Status
							# Check to see if it loaded.
						my_Plist_Status=$( /usr/bin/sudo /bin/launchctl print gui/${myID} | /usr/bin/egrep -c ${loadedPlist} )
						if [ ${my_Plist_Status} -ge 1 ]; then
							/bin/echo "  Result: Job loaded"
						else
							/bin/echo "  Result: Job did NOT load"
						fi
						unset my_Plist_Status
					fi
				fi
			else
					# If the path contains LaunchDaemon we can determine this is a LaunchDaemon
					# and not a LaunchAgent as they get loaded and unloaded differently.
				/bin/echo "    Type: LaunchDaemon"
				/bin/echo "Location: $listOfPlist[$mySelection]"

					# See if the LaunchDaemon is loaded
				my_Plist_Status=$( /usr/bin/sudo /bin/launchctl print system | /usr/bin/egrep -c ${loadedPlist} )
				if [ ${my_Plist_Status} -ge 1 ]; then
					/bin/echo "  Status: Job is loaded"
					/bin/echo "  Action: Unloading the job"
						# If it's loaded, unload it.
					/usr/bin/sudo /bin/launchctl bootout system/${loadedPlist}
					unset my_Plist_Status
						# Check to see if it unloaded.
					my_Plist_Status=$( /usr/bin/sudo /bin/launchctl print system | /usr/bin/egrep -c ${loadedPlist} )
					if [ ${my_Plist_Status} -ge 1 ]; then
						/bin/echo "  Result: Job did NOT unload"
					else
						/bin/echo "  Result: Job unloaded"
					fi
					unset my_Plist_Status
				else
						# If the LaunchDaemon is NOT loaded, then load it.
					/bin/echo "  Status: Job is NOT loaded"
					/bin/echo "  Action: Loading the job"

						# Load the LaunchDaemon
					/usr/bin/sudo /bin/launchctl bootstrap system $listOfPlist[$mySelection]
					unset my_Plist_Status
						# Check to see if the LaunchDaemon loaded.
					my_Plist_Status=$( /usr/bin/sudo /bin/launchctl print system | /usr/bin/egrep -c ${loadedPlist} )
					if [ ${my_Plist_Status} -ge 1 ]; then
						/bin/echo "  Result: Job loaded"
					else
						/bin/echo "  Result: Job did NOT load"
					fi
					unset my_Plist_Status
				fi
			fi
		fi
			/bin/echo ""
	fi
}

	# ---------------------------------------------------------------------
	# UpdateOS and its helpers
	# ---------------------------------------------------------------------

	# Download and install the latest erase-install: _ei_download <release API URL>
_ei_download() {
	emulate -L zsh
	local DOWNLOAD_URL
	DOWNLOAD_URL=$( /usr/bin/curl --silent --url "$1" | /usr/bin/plutil -extract assets.0.browser_download_url raw - )
	/usr/bin/curl --silent -L --url "${DOWNLOAD_URL}" --output "/private/tmp/erase-install.pkg"
	if [[ -e /private/tmp/erase-install.pkg ]]; then
		/usr/sbin/installer -pkg "/private/tmp/erase-install.pkg" -target /
		/bin/rm -Rf "/private/tmp/erase-install.pkg"
	fi
}

	# Print the path of a cached InstallAssistant pkg (first match), or nothing.
_ei_find_pkg() {
	emulate -L zsh
	local -a pkgs=( /Library/Management/erase-install/InstallAssistant-*(N) )
	print -r -- "${pkgs[1]}"
}

	# Install the macOS installer from a pkg, then start the OS install.
	# usage: _ei_install <pkg> <admin password> [startosinstall flags...]
_ei_install() {
	emulate -L zsh
	local pkg=$1 pw=$2 tmpdir
	shift 2

	print -- "\nInstalling the macOS installer application from the package...\n"
	/bin/sleep 2
	/usr/sbin/installer -target / -pkg "${pkg}" -verbose
	print -- ""
	/bin/sleep 2

		# Newest "Install macOS*.app" in /Applications
	local -a apps=( /Applications/Install\ macOS*(N/om[1]) )
	local myInstaller=${apps[1]}
	if [[ -z ${myInstaller} ]]; then
		print -- "\n!! Could not find the macOS installer application !!\n"
		return 1
	fi
	print -- "Updating this Mac from ${myInstaller}\n\n"

		# Credentials for authrestart go in a private (mode 700) temp dir that is removed right away.
	tmpdir=$( /usr/bin/mktemp -d ) || return 1
	/usr/bin/defaults write "${tmpdir}/auth.plist" Username -string "desktopsupport"
	/usr/bin/defaults write "${tmpdir}/auth.plist" Password -string "${pw}"
	/usr/bin/fdesetup authrestart -delayminutes -1 -inputplist < "${tmpdir}/auth.plist"
	/bin/rm -rf "${tmpdir}"

		# A here-string keeps the password out of the process list (unlike /bin/echo | ...)
	"${myInstaller}/Contents/Resources/startosinstall" --agreetolicense --forcequitapps --user desktopsupport --stdinpass "$@" <<< "${pw}"
}

UpdateOS() {
	emulate -L zsh
	setopt local_traps

	local -a flags=()
	local URL="https://api.github.com/repos/grahampugh/erase-install/releases/latest"
	local OLD_VERSION NEW_VERSION myPassword myPKG yn sn OS_VERSION_NUMBER REPLY

		# "UpdateOS -w" (or "w") wipes the computer.
	if [[ ${1} == (-w|w) ]]; then
		flags=( --eraseinstall --newvolumename "Macintosh HD" )
		print -- "\n!! You have chosen to wipe the contents of this computer !!\n"
		trap 'print -- "\n\nExiting...\n"; return' INT
		read -t 10 "?Press Enter to continue (auto-continue in 10s) or Ctrl+C to exit..."
		print -- ""
	fi

	if (( EUID != 0 )); then
		print -- "\n!! You need to elevate to root with sudo -s in order to run this function !!\n"
		return 1
	fi

		# Update erase-install if it is missing or out of date.
	if [[ -e /Library/Management/erase-install/erase-install.sh ]]; then
		OLD_VERSION=$( /Library/Management/erase-install/erase-install.sh --help | /usr/bin/tail -n 1 | /usr/bin/awk -F ' | ' '{print $4}' | /usr/bin/sed 's/v//' | /usr/bin/sed 's/\.//' )
		(( ${#OLD_VERSION} == 3 )) && (( OLD_VERSION *= 10 ))
		NEW_VERSION=$( /usr/bin/curl --silent --url "${URL}" | /usr/bin/plutil -extract "name" raw - | /usr/bin/sed 's/v//' | /usr/bin/sed 's/\.//' )
		(( ${#NEW_VERSION} == 3 )) && (( NEW_VERSION *= 10 ))
		(( NEW_VERSION > OLD_VERSION )) && _ei_download "${URL}"
	else
		_ei_download "${URL}"
	fi

		# -r so a backslash in the password is kept as typed
	print -- ""
	read -rs "myPassword?Enter local admin password: "
	print -- ""
	print -- "Locating a macOS installer pkg..."
	/bin/sleep 2
	myPKG=$( _ei_find_pkg )

	if [[ -z ${myPKG} ]]; then
		print -- "\n!! Could not find a macOS install pkg !!\n"
		print -- "Trying to download it now, once complete re-run this function.\n"
		/Library/Management/erase-install/erase-install.sh --overwrite --pkg --sameos
		print -- ""
		return 1
	fi

	print -- "\nFound: ${myPKG}"
	while true; do
		print -- ""
		read -r "yn?Is this the version of the OS you wish to install? (y/n): "
		case ${yn} in
			[yY] )
				_ei_install "${myPKG}" "${myPassword}" "${flags[@]}"
				return
				;;
			[nN] )
				break
				;;
			* )
				print -- "\n!! I said to enter y or n !!"
				;;
		esac
	done

	while true; do
		print -- ""
		read -r "sn?Would you like me to try to pull down the latest version of the installed OS? (y/n): "
		case ${sn} in
			[yY] )
				print -n -- "\nRemoving "
				/bin/rm -Rfv "${myPKG}"
				print -- "\nDownloading the latest...\n"
				/Library/Management/erase-install/erase-install.sh --overwrite --pkg --sameos
				print -- "\nDone! You can now run UpdateOS again.\n"
				return
				;;
			[nN] )
				print -- ""
				read -r "OS_VERSION_NUMBER?Which version number would you wish to download? "
				print -- ""
				/Library/Management/erase-install/erase-install.sh --pkg --overwrite --version "${OS_VERSION_NUMBER}"
				myPKG=$( _ei_find_pkg )
				_ei_install "${myPKG}" "${myPassword}" "${flags[@]}"
				return
				;;
			* )
				print -- "\n!! I said to enter y or n !!"
				;;
		esac
	done
}

	# ---------------------------------------------------------------------
	# Status and account helpers
	# ---------------------------------------------------------------------

idleTime() {
	emulate -L zsh
	local -i ns s d h m
	ns=$( /usr/sbin/ioreg -c IOHIDSystem | /usr/bin/awk '/HIDIdleTime/ { print $NF; exit }' )
	s=$(( ns / 1000000000 ))
	(( d = s / 86400, h = s % 86400 / 3600, m = s % 3600 / 60, s = s % 60 ))
	print -rn -- "Idle: ${d}d ${h}h ${m}m ${s}s "
	/usr/bin/who -bs | /usr/bin/sed 's/^[[:space:]]*//'
	print -- "\nLogged in Users:\n"
	/usr/bin/who -Hu | /usr/bin/grep -v "ttys"
	print -- ""
	/usr/bin/who -Hu | /usr/bin/grep -v "console"
	print -- ""
}

lockoutStatus() {
	emulate -L zsh
	(( $# )) || { _usage 'lockoutStatus [USERNAME]'; return 1; }
	local myUser="$*" policyData failCount failStamp myDate

		# Read the user's account policy plist straight from dscl; no temp file needed.
	policyData=$( /usr/bin/dscl . read "/Users/${myUser}" dsAttrTypeNative:accountPolicyData | /usr/bin/tail -n +2 | /usr/bin/sed 's/^ //' )
	failCount=$( /usr/bin/plutil -extract failedLoginCount raw - <<< "${policyData}" 2>/dev/null )
	failStamp=$( /usr/bin/plutil -extract failedLoginTimestamp raw - <<< "${policyData}" 2>/dev/null )
	failStamp=${failStamp%%.*}

	if [[ -z ${failStamp} || ${failStamp} == 0 ]]; then
		myDate="N/A"
	else
		myDate=$( /bin/date -r "${failStamp}" )
	fi

	print -- ""
	print -r -- "Failed Login Count: ${failCount:-N/A}"
	print -r -- "Failed Login Timestamp: ${myDate}"
	/usr/bin/pwpolicy -u "${myUser}" --get-effective-policy | /usr/bin/awk -F ' ' '{print $1}' | /usr/bin/sed -e 's/=/: /' -e 's/isDisabled/Account Disabled/'
	print -- ""
}

resetPasswdPolicy() {
		# This will clear the password policies so the user can log back in. Jamf will within 24hrs re-apply the password policies.
	print -- ""
	/usr/bin/pwpolicy -getaccountpolicies | /usr/bin/tail -n +2
	print -- ""
	/usr/bin/sudo /usr/bin/pwpolicy -clearaccountpolicies
	print -- ""
	/usr/bin/pwpolicy -getaccountpolicies | /usr/bin/tail -n +2
	print -- ""
}
