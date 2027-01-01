#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
set -eu
src=$PWD/target/linux/qualcommbe/ipq95xx/base-files/etc/uci-defaults/04_sbe1v1k_bluez
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
cd "$sandbox"
sed -e 's|/tmp/sysinfo/board_name|./board|' -e 's|/etc/bluetooth/main.conf|./main.conf|' "$src" > defaults
apply_defaults() ( . ./defaults )
unchanged() {
	cp main.conf expected
	apply_defaults
	cmp expected main.conf
}
check_pair() {
	awk '
		/^\[/ { le = ($0 == "[LE]"); sections += le }
		/^ScanIntervalDiscovery=/ { if (!le || $0 != "ScanIntervalDiscovery=18") exit 1; i++ }
		/^ScanWindowDiscovery=/ { if (!le || $0 != "ScanWindowDiscovery=7") exit 1; w++ }
		END { if (sections != 1 || i != 1 || w != 1) exit 1 }
	' main.conf
	unchanged
}
echo askey,sbe1v1k > board
apply_defaults
test ! -e main.conf
printf '[General]\nName=preserved\n' > saved
ln -s saved main.conf
unchanged
test -L main.conf
unlink main.conf
cp saved main.conf
apply_defaults
check_pair
grep -qx 'Name=preserved' main.conf
cat > main.conf <<'CONF'
[General]
Name=preserved
[LE]
#ScanIntervalDiscovery=
#ScanWindowDiscovery=
ScanWindowConnect=96
[Policy]
AutoEnable=true
CONF
echo linksys,ln6001 > board
unchanged
echo askey,sbe1v1k > board
apply_defaults
check_pair
grep -qx 'ScanWindowConnect=96' main.conf
grep -qx 'AutoEnable=true' main.conf
for setting in 'ScanIntervalDiscovery=32' ' ScanWindowDiscovery = 9'; do
	printf '[LE]\n%s\n' "$setting" > main.conf
	unchanged
done
if [ -n "${BLUEZ_CONF:-}" ]; then
	cp "$BLUEZ_CONF" main.conf
	apply_defaults
	check_pair
fi
echo 'PASS SBE1V1K BlueZ discovery defaults and preserved overrides'
