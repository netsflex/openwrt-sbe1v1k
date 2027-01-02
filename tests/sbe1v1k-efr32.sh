#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Exercise the procd decision with synthetic files, never run the radio.
set -eu
src=$PWD/package/sbe1v1k/openthread-br/files/efr32.init
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
if [ "$(uname)" = Linux ]; then
	cc -std=c18 -Wall -Wextra -Werror -Ipackage/sbe1v1k/zigbeed/files \
		tests/sbe1v1k-zigbeed.c -lutil -o "$sandbox/pty-test"
	(cd "$sandbox" && ./pty-test)
fi
cd "$sandbox"
sed -e 's|/etc/cpcd/rcp-profile|./profile|' -e 's|/usr/lib/efr32-v6|./lib|' -e 's|/tmp/sysinfo/board_name|./board|' -e 's|/dev/ttyMSM2|/dev/null|g' \
    -e 's|/usr/sbin/zigbeed|./zigbeed|' -e 's|/var/run/zigbeed|./pty|' \
    -e 's|/etc/cpcd/binding.key|./key|' -e 's|/etc/otbr|./otbr|g' -e 's|/var/run/cpcd|./run|g' "$src" > init
# rc.common registers custom commands while sourcing the init script.
extra_command() { echo "$1" >> commands; }
. ./init
test "$(cat commands)" = reset_thread
config_load() { :; }
config_get() {
	case "$1" in
		iid) iid=${thread_iid:-$4} ;;
		*) export "$1=$4" ;;
	esac
}
config_get_bool() {
	case "$1" in
		bluetooth) bluetooth=$bt ;;
		thread) thread=$ot ;;
		zigbee) zigbee=${zb:-$4} ;;
		auto_attach) auto_attach=$4 ;;
	esac
}
logger() { echo "$*" >> messages; }
procd_open_instance() { echo "$1" >> instances; }
procd_set_param() {
	echo "$*" >> params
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
grep -Fxq 'command /usr/bin/cpcd -c /etc/cpcd.conf' params
! grep -q LD_LIBRARY_PATH params || exit 1
for value in pending invalid v6; do
	echo "$value" > profile
	: > instances
	if start_service; then exit 1; fi
	test ! -s instances
done
mkdir lib
touch lib/cpcd lib/libcpc.so.3
chmod +x lib/cpcd
echo 'disable_encryption: false' > lib/cpcd.conf
expect 'cpc bluetooth thread'
grep -Fxq 'command ./lib/cpcd -c ./lib/cpcd.conf' params
test "$(grep -Fxc 'env LD_LIBRARY_PATH=./lib' params)" = 3
touch zigbeed
chmod +x zigbeed
: > params
expect 'cpc bluetooth thread zigbee'
grep -Fxq 'command /usr/libexec/efr32-client zigbee' params
test "$(grep -Fxc 'env LD_LIBRARY_PATH=./lib' params)" = 4
thread_iid=1
expect 'cpc bluetooth thread'
grep -q 'IID 1 is in use' messages
bt=0 ot=0
expect 'cpc zigbee'
mv key saved-key
expect ''
mv saved-key key
zb=0
expect ''
bt=1 ot=1 thread_iid=2
expect 'cpc bluetooth thread'
zb=1
echo v3 > profile
expect 'cpc bluetooth thread'
bt=0
expect 'cpc thread'
ot=0
expect ''
bt=1
expect 'cpc bluetooth'
echo other > board
expect ''
echo 'PASS encrypted CPC startup, v6 Zigbee gating and independent client selection'

# Substitute the socket, backbone and executables, but run the real wrapper.
sed -e 's|/var/run/cpcd|./run|g' -e 's|\[ -S ./run/cpcd_0/ctrl.cpcd.sock \]|true|' \
    -e "s|/etc/zigbeed|$PWD/state|g" -e "s|/var/run/zigbeed|$PWD/pty|g" \
    -e 's|exec /usr/sbin/zigbeed|exec echo|' \
    -e 's|/sys/class/net/|./|' -e 's|exec /usr/sbin/otbr-agent|exec echo|' \
    -e 's|exec /usr/bin/cpc-hci-bridge|exec echo bluetooth|' \
    "${src%/*}/efr32-client" > client
mkdir br-lan
test "$(sh client zigbee)" = "-r spinel+cpc://cpcd_0?iid=1&iid-list=0&cpc-bus-speed=921600 -p $PWD/pty/ttyZigbeeNCP -d 2"
for dir in state pty; do
	test "$(ls -ld "$dir" | cut -c1-10)" = drwx------
done
mv state real-state
ln -s real-state state
if sh client zigbee; then exit 1; fi
rm state
ln -s /proc/0/fd/0 pty/ttyZigbeeNCP
stop_service thread
test -L pty/ttyZigbeeNCP
stop_service zigbee
test ! -L pty/ttyZigbeeNCP
echo 'PASS private Zigbeed state and EZSP path'
service_running() { test "$1" = thread && test "$running" = 1; }
procd_send_signal() {
	test "$*" = 'efr32 thread 15' || exit 1
	test "$signal_ok" = 1 || return 1
	test "$(sh client bluetooth)" = bluetooth || exit 1
	sh client thread br-lan 2 0 > launch
}
sleep() { :; }
running=0 signal_ok=1
if reset_thread; then exit 1; fi
test ! -d run/efr32-reset-thread
running=1 signal_ok=0
if reset_thread 2>/dev/null; then exit 1; fi
test ! -d run/efr32-reset-thread
signal_ok=1
normal=$(sh client thread br-lan 2 0)
case "$normal" in *cpc-stack-reset*) exit 1 ;; esac
reset_thread
test "$(cat launch)" = "$normal&cpc-stack-reset"
test "$(sh client thread br-lan 2 0)" = "$normal"
echo 'PASS one-shot Thread stack reset and failed request cleanup'
