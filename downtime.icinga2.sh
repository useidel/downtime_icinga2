#!/bin/bash

PATH=/bin:/usr/bin:/usr/local/bin
export PATH

MYNAME=${0##*/}

# bash builtin instead of date(1)
printf -v MYSTARTTIME '%(%s)T' -1
# default maintenance window duration is 2 hours
MYDURATION=7200

# your icinga instance credentials can be hard coded here
# or (better) put into the file below which is read if it exists
MYICINGAADMIN=icinga2adminuser
MYICINGAPWD=icinga2adminpassword

MYICINGAHOST=youricinga2host.example.com
MYICINGAPORT=5665
# CA certificate of the icinga2 instance (e.g. /var/lib/icinga2/certs/ca.crt) - if empty the certificate is NOT checked
MYCACERT=""
MYSERVER=""

# default is to not cover children of the object - the variable MYCHILDHANDLE could be derived from that
# will cover this in future releases
MYCOVERCHILDS=OFF
MYCHILDHANDLE="DowntimeNoChildren" # alternative is: DowntimeTriggeredChildren
MYALLSERVICE="true" # if MYCHILDHANDLE=DowntimeTriggeredChildren set this to false and more actions are needed

# default maintenance message and by whom
MYCOMMENT="Known problem or simple restart"
MYAUTHOR="Icinga2-Boss"

# optional config file to override any of the settings above (keep it chmod 600)
MYCONFIG=~/.downtime.icinga2.conf
if [ -r "$MYCONFIG" ]; then
	. "$MYCONFIG"
fi

MYDOWNTIMESET=OFF # default is removing downtimes (OFF) ... adding downtimes is ON

# ln -s downtime.icinga2.sh downtime.off.sh
# ln -s downtime.icinga2.sh downtime.on.sh

case "$MYNAME" in # needs to be adapted to the actual name of the (soft) links (see previous comments)
	*.on.*)
		MYDOWNTIMESET=ON
		;;
esac

print_usage() {
echo
echo " This will set/remove a server including all child services in/from Icinga2 maintenance."
echo
echo
if [ "x${MYDOWNTIMESET}y" == xONy ]; then
	echo " Usage: $MYNAME -s <server> <-h icingahost> <-u adminname> <-p password> <-d downtimelength> <-c> <-m comment>"
	echo
	echo "   -s: the server you want to add a downtime"
else
	echo " Usage: $MYNAME -s <server> <-h icingahost> <-u adminname> <-p password>"
	echo
	echo "   -s: the server you want to remove a downtime"
fi
echo "   -h: where the icinga2 instance is running"
echo "   -u: the name of the icinga2 admin user"
echo "   -p: the password of the icinga2 admin user"
if [ "x${MYDOWNTIMESET}y" == xONy ]; then
	echo "   -d: in seconds starting from now (default is 7200)"
	echo "   -c: also cover child hosts of the server (as defined by Icinga2 dependencies)"
	echo "   -m: comment of the downtime (default is \"$MYCOMMENT\")"
fi
echo
}

# routine to print an error message and leave
die() {
echo
echo " $1"
echo
exit 1
}

# routine to check if a particular command is available (bash builtin instead of which)
check_command() {
command -v "$1" > /dev/null 2>&1 || die "command $1 is not available or not in a standard path"
}

# test routine if the provide figure is a positive integer
check_positivenumber(){
if ! [[ "$1" =~ ^[0-9]+$ && "$1" -gt 0 ]]; then
	die "$1 is not a positive integer"
fi
}

# escape backslashes and double quotes so a string can be used inside JSON or a curl config
escape_string() {
MYESCAPED=${1//\\/\\\\}
echo "${MYESCAPED//\"/\\\"}"
}

# wrapper for all calls of the icinga2 API: $1 = HTTP method, $2 = URL path, $3 = JSON body (optional),
# $4 = an additional HTTP status which is accepted as success (optional)
# prints the answer of the API and returns non-zero if curl or the API reported an error
# the credentials are handed over via stdin so they do not show up in the process list
icinga_api() {
MYCURLTLS=(-k)
if [ -n "$MYCACERT" ]; then
	MYCURLTLS=(--cacert "$MYCACERT")
fi
MYCURLDATA=()
if [ -n "$3" ]; then
	MYCURLDATA=(-d "$3")
fi
MYRESPONSE=$(curl "${MYCURLTLS[@]}" -s -S -K - -H 'Accept: application/json' -X "$1" \
	"https://$MYICINGAHOST:$MYICINGAPORT/v1/$2" "${MYCURLDATA[@]}" -w '\n%{http_code}' <<EOF
user = "$(escape_string "$MYICINGAADMIN:$MYICINGAPWD")"
EOF
)
MYRC=$?
MYHTTPCODE=${MYRESPONSE##*$'\n'}
echo "${MYRESPONSE%$'\n'*}"
if [ $MYRC -ne 0 ]; then
	return $MYRC
fi
case "$MYHTTPCODE" in
	2??|"$4")
		return 0
		;;
	*)
		echo " HTTP status $MYHTTPCODE returned by $MYICINGAHOST for $2" >&2
		return 1
		;;
esac
}

# can reach the icinga API (and are the credentials valid) - replaces the ICMP check
check_icingaapi() {
echo
echo " ... checking for $MYICINGAHOST ..."
echo
icinga_api GET "" > /dev/null || die "Icinga2 API on $MYICINGAHOST:$MYICINGAPORT not reachable or credentials wrong"
}

# test routine to cover the usage of DNS aliases for a such an object instead of the real hostname
# and as well if FQDNs are used
check_dns(){
echo
echo " Server $1 unknown - will try local DNS alias"
echo
check_command host
mapfile -t MYSERVERARRAY < <(host "$1")
if [ "X${MYSERVERARRAY[1]}Y" = "XY" ]; then
	if [[ "${MYSERVERARRAY[0]}" == *Host* ]]; then
		die "Server $1 locally unknown or hostname resolution not available"
	else
		MYSERVER=${MYSERVERARRAY[0]%%.*}
	fi
else
	MYSERVER=${MYSERVERARRAY[1]%%.*}
fi
}

# test routine if that server is a valid object on the icinga instance
check_hostobject(){
[[ $(icinga_api GET objects/hosts "{\"filter\": \"host.name==\\\"$1\\\"\"}" 2> /dev/null) == *__name* ]]
}

# set a downtime: $1 = Host or Service, $2 = additional JSON attributes (optional)
set_downtime() {
icinga_api POST actions/schedule-downtime "{\"type\": \"$1\", \"filter\": \"host.name==\\\"$MYSERVER\\\"\", \"start_time\": $MYSTARTTIME, \"end_time\": $MYENDTIME, \"author\": \"$(escape_string "$MYAUTHOR")\", \"comment\": \"$(escape_string "$MYCOMMENT")\"$2, \"pretty\": true }"
}

# remove a downtime: $1 = Host or Service, $2 = an additional HTTP status which is accepted (optional)
remove_downtime() {
icinga_api POST actions/remove-downtime "{\"type\": \"$1\", \"filter\": \"host.name==\\\"$MYSERVER\\\"\", \"pretty\": true }" "$2"
}

if [ "$#" -lt 2 ]; then
	print_usage
	exit 1
fi

# we are checking if curl is available
check_command curl

# first collect all options - the checks need -h/-u/-p which may come after -s
while getopts "s:h:d:u:p:cm:" OPT
do
	case "$OPT" in
	s)
		MYSERVER=$OPTARG
		;;
	h)
		MYICINGAHOST=$OPTARG
		;;
	d)
		MYDURATION=$OPTARG
		check_positivenumber "$MYDURATION"
		;;
	u)
		MYICINGAADMIN=$OPTARG
		;;
	p)
		MYICINGAPWD=$OPTARG
		;;
	c)
		MYCOVERCHILDS=ON
		;;
	m)
		MYCOMMENT=$OPTARG
		if [ "X${MYCOMMENT}Y" = "XY" ]; then
			die "the comment of the downtime must not be empty"
		fi
		;;
	*)
		print_usage
		exit 1
	esac
done

if [ "X${MYSERVER}Y" = "XY" ]; then
	print_usage
	exit 1
fi

# bash arithmetic instead of bc
MYENDTIME=$((MYSTARTTIME + MYDURATION))

check_icingaapi

if ! check_hostobject "$MYSERVER"; then
	check_dns "$MYSERVER"
	check_hostobject "$MYSERVER" || die "Server $MYSERVER is not known to Icinga2 on $MYICINGAHOST"
fi

echo
echo " Trying to reach Icinga2 instance on $MYICINGAHOST ..."
echo

MYERRORS=0

if [ "x${MYDOWNTIMESET}y" == xONy ]; then
	if [ "x${MYCOVERCHILDS}y" == xOFFy ]; then
		# we set the downtime on the server
		set_downtime Host ", \"all_services\": $MYALLSERVICE, \"child_options\": \"$MYCHILDHANDLE\"" || ((MYERRORS++))
	else
		MYALLSERVICE=false
		MYCHILDHANDLE=DowntimeTriggeredChildren
		# we set the downtime on the server w/o its services which would lead to duplicates
		set_downtime Host ", \"all_services\": $MYALLSERVICE, \"child_options\": \"$MYCHILDHANDLE\"" || ((MYERRORS++))
		# and now we set the downtime of the services of the server
		set_downtime Service || ((MYERRORS++))
	fi
else
	# we remove the server downtime (covers keepalive)
	remove_downtime Host || ((MYERRORS++))
	# we remove the servers services downtime if they are not removed automatically
	# 404 (no objects found) is fine here - e.g. the server has no services
	remove_downtime Service 404 || ((MYERRORS++))
fi

if [ $MYERRORS -ne 0 ]; then
	echo
	echo " Something went wrong. :-("
	echo " Icinga downtime is probably not set/removed!"
	echo " Please check!"
	echo
	exit 1
fi
