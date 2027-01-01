#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Run the production hooks with synthetic UCI, mount table and block device.
set -eu
src=$PWD/target/linux/qualcommbe/ipq95xx/base-files
test -x "$src/etc/init.d/sbe1v1k-extroot"
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
cd "$sandbox"
sed -e 's|/tmp/|$PWD/tmp/|g' -e 's|/overlay/|$PWD/overlay/|g' \
    -e 's|-C /overlay |-C "$PWD/overlay" |g' \
    -e 's| /etc/config/| "$PWD/overlay/upper"/etc/config/|g' \
    -e 's|/sysupgrade.tgz|$PWD/sysupgrade.tgz|g' -e 's|/dev/kmsg|kmsg|g' \
    -e 's|/proc/mounts|mounts|g' -e 's|/sys/class/block/mmcblk0p42/uevent|uevent|g' \
    -e 's|\[ -b "$dev" \]|[ -f device ]|g' \
    "$src/lib/preinit/81_sbe1v1k_extroot" "$src/etc/init.d/sbe1v1k-extroot" > hooks
boot_hook_add() { :; }
board_name() { echo askey,sbe1v1k; }
block() { echo "/dev/mmcblk0p42: UUID=\"$uuid_mock\" TYPE=\"ext3\""; }
mount() { rmdir "$6" && ln -s "$PWD/disk" "$6"; }
umount() { unlink "$1"; }
sync() { :; }
logger() { :; }
reboot() { echo reboot >> reboots; }
uci() {
	case "$*" in
		'-q show fstab') echo 'fstab.@mount[12]=mount' ;;
		*.target) echo /overlay ;;
		*.enabled) cat overlay/upper/etc/config/fstab ;;
		*.uuid) echo aabb-1234 ;;
		set*) echo 0 > overlay/upper/etc/config/fstab ;;
		'commit fstab') : ;;
		*) return 1 ;;
	esac
}
mv() {
	case "$1:$scenario" in .extroot-stage.*/work:interrupt) return 1 ;; esac
	command mv "$@"
}
. ./hooks
for scenario in normal deleted_marker tgz ready invalid wrong_disk ordinary mismatch disabled nonconfig full interrupt mounted missing; do
(
	mkdir "$scenario"
	cd "$scenario"
	mkdir -p tmp overlay/upper/etc/config disk/upper/etc/config disk/upper/usr/bin disk/work
	echo old > disk/upper/usr/bin/old
	echo 1 > disk/upper/etc/config/fstab
	echo 1 > overlay/upper/etc/config/fstab
	echo retained > overlay/upper/etc/config/network
	echo archive > tmp/sysupgrade.tar
	echo '/dev/mmcblk0p29 /overlay f2fs rw,noatime 0 0' > mounts
	echo PARTNAME=user_data > uevent
	touch device
	ln -s 1 overlay/.fs_state
	uuid_mock=aabb-1234
	case "$scenario" in
		deleted_marker)
			rm overlay/.fs_state
			mkdir disk/etc
			touch disk/etc/.extroot-default
			echo old-root > disk/etc/.extroot-uuid ;;
		tgz) mv tmp/sysupgrade.tar sysupgrade.tgz ;;
		ready) ln -sf 2 overlay/.fs_state ;;
		invalid) rm overlay/.fs_state; touch overlay/.fs_state ;;
		wrong_disk) echo '/dev/mmcblk0p42 /overlay ext3 rw 0 0' > mounts ;;
		ordinary) rm tmp/sysupgrade.tar overlay/.fs_state ;;
		mismatch) uuid_mock=ffff-0000 ;;
		disabled) echo 0 > overlay/upper/etc/config/fstab ;;
		nonconfig) mkdir overlay/upper/lib ;;
		mounted) echo '/dev/mmcblk0p42 /other ext3 rw 0 0' >> mounts ;;
		missing) rm device ;;
	esac
	sbe1v1k_capture_extroot || test "$scenario" = nonconfig
	rm -f tmp/sysupgrade.tar sysupgrade.tgz
	rm -f overlay/.fs_state
	ln -sf 2 overlay/.fs_state
	if [ "$scenario" = full ]; then
		tar() { return 1; }
	fi
	case "$scenario" in
		full|interrupt|mounted|missing) if boot; then exit 1; fi ;;
		*) boot ;;
	esac
	boot
	case "$scenario" in
		normal|deleted_marker|tgz)
			if [ "$scenario" = deleted_marker ]; then
				grep -qx old-root disk/.extroot-backup.*/.extroot-uuid
				test ! -e disk/etc/.extroot-uuid
				test -e disk/etc/.extroot-default
			fi
			test "$(wc -l < reboots)" -eq 1
			test ! -e disk/upper/usr/bin/old
			test -f disk/.extroot-backup.*/upper/usr/bin/old
			test -d disk/work
			grep -qx retained disk/upper/etc/config/network
			grep -qx 1 disk/upper/etc/config/fstab
			grep -qx 1 overlay/upper/etc/config/fstab ;;
		*)
			test ! -e reboots
			test -f disk/upper/usr/bin/old
			case "$scenario" in
				ordinary|mismatch|invalid|ready|wrong_disk) grep -qx 1 overlay/upper/etc/config/fstab ;;
				*) grep -qx 0 overlay/upper/etc/config/fstab ;;
			esac ;;
	esac
	echo "PASS $scenario"
)
done
