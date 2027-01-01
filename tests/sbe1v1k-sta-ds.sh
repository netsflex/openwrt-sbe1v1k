#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Read-only. Run on the router during bidirectional forwarded traffic.
# ssh router 'sh -s -- wl0.1-sta0 10' < tests/sbe1v1k-sta-ds.sh
set -eu

dev=${1:-wl0.1-sta0}
seconds=${2:-10}
debug=/sys/kernel/debug
param=/sys/module/ath12k_wifi7/parameters/ppe_ds_sta

fail() { echo "$*" >&2; exit 1; }
case "$seconds" in
	''|*[!0-9]*|0) fail "Use a positive sampling interval in seconds" ;;
esac
[ -r "$param" ] || fail "No ppe_ds_sta parameter in the loaded ath12k_wifi7 module"
echo "ppe_ds_sta=$(cat "$param") (sampled at authorization)"
iw dev "$dev" link | awk '$1 == "freq:" && $2 >= 4900 && $2 < 5925 {ok=1} END {exit !ok}' ||
	fail "$dev is not connected on 5 GHz"

radio=
for file in "$debug"/ath12k/*/direct_switch; do
	[ -r "$file" ] || continue
	if awk -v dev="$dev" '$1 == "sta_uplink:" dev {ok=1} END {exit !ok}' "$file"; then
		[ -z "$radio" ] || fail "Ambiguous STA binding for $dev"
		radio=$file
	fi
done
[ -n "$radio" ] || fail "No Direct Switch peer for $dev. Check authorization and the band mask."

sample() {
	awk -v dev="$dev" '
		$1 == "sta_uplink:" dev { binding=$2 "/" $3 "/" $4 }
		{
			for (i=1; i<=NF; i++) {
				split($i, pair, ":")
				value[pair[1]]=pair[2]
			}
		}
		END {
			if (!binding || value["started"] != 1 || value["stopped"] != "0" ||
			    value["faulted"] != "0" || value["bad_cookie"] != "0" ||
			    !("tx_acked" in value) || !("rx_recycled" in value)) exit 1
			print binding, value["peers"], value["tx_acked"], value["rx_recycled"]
		}
	' "$radio"
}

first=$(sample) || fail "Inactive, faulted or incomplete Direct Switch counters"
echo "$radio   $dev   $first (binding, peers, TX ACKs, recycled RX)"
sleep "$seconds"
last=$(sample) || fail "Direct Switch stopped, disconnected or reported an error"
echo "$radio   $dev   $last"
awk -v first="$first" -v last="$last" 'BEGIN {
	split(first, a); split(last, b)
	if (a[1] != b[1]) { print "Binding changed during sample"; exit 1 }
	tx=b[3]-a[3]; rx=b[4]-a[4]
	printf "Radio delta: TX ACKs %.0f, recycled RX %.0f\n", tx, rx
	if (tx < 0 || rx < 0) { print "Counters reset"; exit 1 }
	if (a[2] != 1 || b[2] != 1) {
		print "Inconclusive: other peers share these radio counters"; exit 2
	}
	if (!tx || !rx) {
		print "Inconclusive: repeat with forwarded traffic in both directions"; exit 2
	}
}'
