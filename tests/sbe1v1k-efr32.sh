#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Exercise the procd decision with synthetic files, never run the radio.
set -eu
src=$PWD/package/sbe1v1k/openthread-br/files/efr32.init
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
cd "$sandbox"
sed -e 's|/tmp/sysinfo/board_name|./board|' -e 's|/dev/ttyMSM2|/dev/null|g' \
    -e 's|/etc/cpcd/binding.key|./key|' -e 's|/etc/otbr|./otbr|g' -e 's|/var/run/cpcd|./run|g' "$src" > init
. ./init
config_load() { :; }
config_get() { export "$1=$4"; }
config_get_bool() {
	case "$1" in
		bluetooth) bluetooth=$bt ;;
		thread) thread=$ot ;;
		auto_attach) auto_attach=$4 ;;
	esac
}
logger() { echo "$*" >> messages; }
procd_open_instance() { echo "$1" >> instances; }
procd_set_param() {
	case " $* " in *" --bind "*|*" --unbind "*|*" --firmware-update "*) exit 1 ;; esac
}
procd_close_instance() { :; }
expect() {
	: > instances
	start_service
	test "$(xargs < instances)" = "$1"
}
bt=1 ot=1
echo askey,sbe1v1k > board
expect ''
grep -q 'No binding attempted' messages
touch key
expect ''
echo fixture > dummy
ln -sf dummy key
expect ''
rm key
mv dummy key
expect 'cpc bluetooth thread'
bt=0
expect 'cpc thread'
ot=0
expect ''
bt=1
expect 'cpc bluetooth'
echo other > board
expect ''
echo 'PASS encrypted CPC startup and independent client selection'
