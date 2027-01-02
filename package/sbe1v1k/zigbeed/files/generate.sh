#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -eu
export HOME=$PWD/home
mkdir -p "$HOME"
export JAVA_TOOL_OPTIONS="-Duser.home=$HOME"
slc=$(find "$PWD/slc" -type f -name slc -print -quit)
test -x "$slc"
test -x "$PWD/py/python/bin/python3"
"$slc" signature trust --no-daemon --ignore-slt --sdk "$PWD/sdk"
cp -R sdk/protocol/zigbee/app/projects/zigbeed project
sed -i.bak 's/id: zigbee_recommended_linux_arch/id: zigbee_aarch64_cortex_a72_gcc_12_3_0_musl/' project/zigbeed.slcp
"$slc" generate --no-daemon --ignore-slt --tool-path="$PWD/py/python" \
    -s "$PWD/sdk" -p "$PWD/project/zigbeed.slcp" -d "$PWD/build" -o makefile
grep -q 'aarch64_cortex-a72_gcc-12.3.0_musl/zigbee-pro-stack/' build/zigbeed.project.mak
