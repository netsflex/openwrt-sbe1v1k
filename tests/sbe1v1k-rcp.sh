#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
set -eu
root=$PWD
pkg=$root/package/sbe1v1k/cpc-daemon-v6
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
cd "$sandbox"
mkdir lib hci
python3 "$root/tests/sbe1v1k-xmodem.py" "$pkg/src"
flags=
if [ "$(uname)" != Linux ]; then flags=-DCHECK_ONLY; fi
cc $flags -Wall -Wextra -Werror "$pkg/src/guard.c" -o guard
PYTHONPATH=$root/scripts/efr32 python3 -B - <<'PY'
from board import BASE, MAGIC, NVM, Path, encode, struct, zlib
app = bytearray(512)
struct.pack_into('<II', app, 0, 0x20008000, BASE+1)
struct.pack_into('<I', app, 52, BASE+64)
app[64:80] = MAGIC
app[92] = 0x22
struct.pack_into('<7I', app, 128, NVM, 40960, 0, 200, 254, 0, 0)
Path('stock').write_bytes(encode(app))
version = b'SL-OPENTHREAD/2.7.3.0_GitHub-fb0446f53'
app[200:200+len(version)] = version
data = encode(app)
Path('app').write_bytes(data)
Path('short').write_bytes(data[:-4])
Path('crc').write_bytes(data[:-1]+bytes([data[-1]^1]))
for offset in (52, 60, 64+128, 64+52):
    bad = bytearray(data[:-4])
    bad[offset] ^= 1
    Path(f'bad{offset}').write_bytes(bad+struct.pack('<I', zlib.crc32(bad)))
PY
reject() { if "$@" >log 2>&1; then echo "Unexpected success: $*"; exit 1; fi; }
./guard check-v6 app
./guard check stock
reject ./guard check-v6 stock
for bad in bad* short crc; do reject ./guard check "$bad"; done

# Run maintenance only against fake devices, service, uploader and profile.
digest=$(sha256sum app | cut -d' ' -f1)
stock=$(sha256sum stock | cut -d' ' -f1)
sed -e "s/^stock=.*/stock=$stock/" -e 's|^lib=.*|lib=./lib|' \
	-e 's|^profile=.*|profile=./profile|' -e 's|^service=.*|service=./service|' \
	-e 's|^lock=.*|lock=./lock|' -e 's|/tmp/sysinfo/board_name|./board|' \
	-e 's|/dev/ttyMSM2|/dev/null|' -e 's|/dev/gpiochip0|/dev/null|' \
	-e 's|/sys/class/bluetooth/hci0|./hci|' -e 's|/etc/cpcd.conf|./lib/cpcd.conf|' \
	-e 's/^ls -ln ..key. /echo "-rw------- 1 0 0 33" /' "$pkg/files/efr32-maint" > maint
echo askey,sbe1v1k > board
printf '%s\n' 'disable_encryption: false' 'binding_key_file: /etc/cpcd/binding.key' > lib/cpcd.conf
touch lib/libcpc.so.3
cat > lib/efr32-guard <<'SH'
#!/bin/sh
if [ "$1" = flash ]; then
	test "$(cat profile)" = pending || exit 1
	echo flash >> events
	exit "${FAIL:-0}"
else
	exec ./guard "$@"
fi
SH
printf '%s\n' '#!/bin/sh' 'echo "$1" >> events' > service
printf '%s\n' '#!/bin/sh' 'exit "${FAIL:-0}"' > lib/cpcd
chmod +x service lib/cpcd lib/efr32-guard
cat > run <<'SH'
uci() { echo 1; }
pidof() {
	case " $* " in *" zigbeed "*) [ "${ZIGBEE_BUSY:-0}" != 1 ] || return 0 ;; esac
	test "$(tail -1 events)" = start
}
sync() { :; }
sleep() { :; }
timeout() {
	if [ "$1" = -s ]; then shift 2; fi
	shift
	if [ "$1" = ot-ctl ]; then echo "SL-OPENTHREAD/${VERSION:-2.7.3.0}_test"; else "$@"; fi
}
. ./maint
SH
sh run check-stock stock
sh run check-v6 app "$digest"
reject sh run upgrade app "$digest" stock
reject sh run upgrade app wrong stock --confirm
reject sh run upgrade app "$digest" app --confirm
test ! -e events && test ! -e profile || exit 1
sh run upgrade app "$digest" stock --confirm
test "$(cat profile)" = v6
test "$(xargs < events)" = 'stop flash start'
sh run upgrade app "$digest" stock --confirm
test "$(cat profile)" = v6
reject env ZIGBEE_BUSY=1 sh run recover stock --confirm
grep -q 'Radio busy' log
test "$(tail -1 events)" = stop
reject env FAIL=1 sh run recover stock --confirm
test "$(cat profile)" = pending
test ! -e lock
reject sh run upgrade app "$digest" stock --confirm
reject sh run recover stock --confirm
test "$(cat profile)" = pending
test "$(tail -1 events)" = stop
VERSION=2.2.3.0 sh run recover stock --confirm
test "$(cat profile)" = v3
echo 'PASS GBL validation, interrupted transfer, failed health check and recovery'
