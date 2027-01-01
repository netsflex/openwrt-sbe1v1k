#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Read-only. Run on the router during bidirectional forwarded traffic.
# ssh router 'sh -s' < tests/sbe1v1k-sta-ds.sh
# Optional arguments: STA interface, sampling interval in seconds.
set -eu

dev=${1:-}
seconds=${2:-10}
debug=/sys/kernel/debug
param=/sys/module/ath12k_wifi7/parameters/ppe_ds_sta

fail() { echo "$*" >&2; exit 1; }
case "$seconds" in
	''|*[!0-9]*|0) fail "Use a positive sampling interval in seconds" ;;
esac
[ -r "$param" ] || fail "No ppe_ds_sta parameter in the loaded ath12k_wifi7 module"
echo "ppe_ds_sta=$(cat "$param") (sampled at authorization)"
# Discover active bindings, including STA interfaces without a default route.
# Do not assume a radio number, frequency, order, or netifd naming scheme.
radio=
ambiguous="Multiple active STA bindings. Specify the interface as argument 1."
for file in "$debug"/ath12k/*/direct_switch; do
	[ -r "$file" ] || continue
	matches=$(awk -v dev="$dev" '
		/^sta_uplink:/ {
			sub(/^sta_uplink:/, "", $1)
			if (dev != "" && $1 != dev) next
			if (++n > 1) exit 2
			print $1
		}' "$file") || fail "$ambiguous"
	[ -n "$matches" ] || continue
	[ -z "$radio" ] || fail "$ambiguous"
	radio=$file
	selected=$matches
done
[ -n "$radio" ] || fail "No matching STA Direct Switch peer. Check authorization and the band mask."
dev=$selected
freq=$(iw dev "$dev" link | awk '$1 == "freq:" {print $2; exit}')
[ -n "$freq" ] || fail "$dev has no associated channel"
echo "STA $dev at $freq MHz"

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
