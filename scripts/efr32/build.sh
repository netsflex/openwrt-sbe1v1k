#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Run in a disposable directory with tools on PATH and SDK already verified.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
sdk=${SDK_ROOT:?Set SDK_ROOT to the verified Simplicity SDK 2025.6.3}
gcc=$(command -v arm-none-eabi-gcc)
export ARM_GCC_DIR=$(dirname "$(dirname "$gcc")")
test ! -e build || { echo 'Use a fresh build directory' >&2; exit 1; }
slc generate --no-daemon --ignore-slt --tool-path="${PY_ADAPTER:?Set PY_ADAPTER}" \
  --toolchain-locations="gcc:$gcc" -s "$sdk" \
  -p "$sdk/protocol/openthread/sample-apps/ot-ncp/rcp-uart-802154-blehci.slcp" \
  -d "$PWD/build" -o makefile --with=EFR32MG21A020F512IM32,cpc_security_secondary \
  --configuration=SL_CPC_SECURITY_ENABLED:1,SL_CPC_SECURITY_BINDING_KEY_METHOD:SL_CPC_SECURITY_BINDING_KEY_ECDH,SL_CPC_DRV_UART_VCOM_BAUDRATE:921600,SL_CPC_DRV_UART_VCOM_FLOW_CONTROL_TYPE:usartHwFlowControlCtsAndRts,SL_CLOCK_MANAGER_HFXO_FREQ:38400000,SL_CLOCK_MANAGER_HFXO_CTUNE:140,SL_RAIL_UTIL_RSSI_OFFSET:-11
python3 "$here/board.py" configure
make -C build -j4 -f rcp-uart-802154-blehci.Makefile release
python3 "$here/board.py" package
