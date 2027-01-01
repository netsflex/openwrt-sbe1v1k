#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
cd "$(mktemp -d)"
fetch() {
    curl -fLSs --retry 3 "$2" -o "$1"
    echo "$3  $1" | sha256sum -c -
}
site=https://updates.silabs.com/studio/v6/updates/update_site/archives
fetch sdk.zip https://github.com/SiliconLabs/simplicity_sdk/releases/download/v2025.6.3/simplicity-sdk.zip \
    c7cf5c002e26f6561fbbd392b9c6e159c607f77d92cbb55abad0ff7b0ff4cbf8
fetch slc.zip "$site/slc-cli/6.0.22/slc-cli.linux.gtk.x86_64.zip" \
    f05e078b369d7e7dbfa31bdd2ad8edf61f04a9291393deab4702137639ba7d19
fetch python.zip "$site/python/3.10.3/python.3.10.3.gtk.linux.x86_64.zip" \
    26f56b1cfa05b2b3b7dafb2c2a5e3c19498389c34dfe68be800f71f476c86363
fetch gcc.tar.xz https://armkeil.blob.core.windows.net/developer/Files/downloads/gnu/14.2.rel1/binrel/arm-gnu-toolchain-14.2.rel1-x86_64-arm-none-eabi.tar.xz \
    62a63b981fe391a9cbad7ef51b17e49aeaa3e7b0d029b36ca1e9c3b2a9b78823
for name in slc python sdk; do unzip -qo "$name.zip" -d "$name"; done
tar -xf gcc.tar.xz
export SDK_ROOT=$PWD/sdk
# The Linux zip also contains bin/apack.json. Its executable path is
# relative to the pack root, so a recursive first match can select bin/bin.
export PY_ADAPTER=$PWD/python/python
test -f "$PY_ADAPTER/apack.json"
"$PY_ADAPTER/bin/python3" --version
export PATH="$(dirname "$(find "$PWD/slc" -type f -name slc -print -quit)"):$PWD/arm-gnu-toolchain-14.2.rel1-x86_64-arm-none-eabi/bin:$JAVA_HOME_21_X64/bin:$PATH"
slc signature trust --no-daemon --ignore-slt --sdk "$SDK_ROOT"
if ! bash "$here/build.sh"; then
    tail -n 100 "$HOME/.silabs/logs/slc/uc.core.log" || true
    exit 1
fi
cc -Wall -Wextra -Werror "$GITHUB_WORKSPACE/package/sbe1v1k/cpc-daemon-v6/src/guard.c" -o guard
./guard check-v6 artifacts/*.gbl
cp -R artifacts "$GITHUB_WORKSPACE/rcp-artifacts"
