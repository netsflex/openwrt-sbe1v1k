#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""SBE1V1K board settings and application-only Gecko GBL v3 packaging."""
import hashlib
from pathlib import Path
import re
import struct
import subprocess
import sys
import zlib

BASE = 0x4000
NVM = 0x74000
CONFIG = Path("build/config")
MAGIC = bytes.fromhex("13b779fac925ddb7adf3cfe0f1b614b8")
STOCK = "9803d7b8de21ab3bb1293cc580a61959873e01d9c5d233d807bb59de0ea1b624"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def configure():
    # The unassigned USART pins are commented out in SLC's generated template.
    uart = CONFIG / "sl_cpc_drv_uart_usart_vcom_config.h"
    text = uart.read_text()
    pins = dict(PERIPHERAL="USART0", PERIPHERAL_NO=0)
    for signal, pin in dict(TX=5, RX=6, CTS=4, RTS=0).items():
        pins[signal + "_PORT"] = "gpioPortA"
        pins[signal + "_PIN"] = pin
    for name, value in pins.items():
        key = "SL_CPC_DRV_UART_VCOM_" + name
        text, count = re.subn(r"^(?:// )?#define " + key + r"[ \t]+\w+",
                              f"#define {key} {value}", text, flags=re.M)
        require(count == 1, key)
    uart.write_text(text.replace('#warning "CPC USART peripheral not configured"', ''))
    config = text + (CONFIG / "sl_cpc_security_config.h").read_text()
    for setting, value in {
        "SECURITY_ENABLED": "1",
        "SECURITY_BINDING_KEY_METHOD": "SL_CPC_SECURITY_BINDING_KEY_ECDH",
        "DRV_UART_VCOM_BAUDRATE": "921600",
        "DRV_UART_VCOM_FLOW_CONTROL_TYPE": "usartHwFlowControlCtsAndRts",
    }.items():
        require(re.search(r"^#define SL_CPC_" + setting + r"\s+" + value + r"$", config, re.M), setting)


def word(data, offset):
    return struct.unpack_from("<I", data, offset)[0]


def check_app(app):
    require(len(app) % 4 == 0 and 64 <= len(app) <= NVM - BASE, "application bounds")
    require(BASE <= word(app, 4) < BASE + len(app) and word(app, 4) & 1, "reset vector")
    offset = word(app, 52) - BASE
    require(0 <= offset <= len(app) - 56 and app[offset:offset+16] == MAGIC, "app properties")
    require(word(app, offset+20) == 0, "expected unsigned application")
    props = app[offset+28:offset+56]
    require(word(props, 0) == 0x22, "expected multiprotocol RCP")
    # NVM3 default init record, excluding relocated pointers.
    matches = [i for i in range(0, len(app)-27, 4)
               if app[i:i+8] == struct.pack("<II", NVM, 40960)
               and app[i+12:i+24] == struct.pack("<III", 200, 254, 0)]
    require(len(matches) == 1, "unexpected NVM3 layout")
    print(f"NVM3 record at {BASE+matches[0]:#x}, range [0x74000,0x7e000)")
    return props


def tag(kind, payload):
    return struct.pack("<II", kind, len(payload)) + payload


def encode(app):
    # Same four tags as the factory application. No erase, bootloader or SE payload.
    image = tag(0x03a617eb, struct.pack("<II", 0x03000000, 0))
    image += tag(0xf40a0af4, check_app(app))
    image += tag(0xfd0303fd, struct.pack("<I", BASE) + app)
    image += struct.pack("<II", 0xfc0404fc, 4)
    return image + struct.pack("<I", zlib.crc32(image))


def audit_stock(path):
    data = Path(path).read_bytes()
    require(hashlib.sha256(data).hexdigest() == STOCK, "unknown factory image")
    require(encode(data[64:-12]) == data, "GBL round trip failed")
    print("Verified original application and byte-identical GBL round trip")


def package():
    base = Path("build/build/release/rcp-uart-802154-blehci")
    symbols = subprocess.check_output(["arm-none-eabi-nm", base.with_suffix(".out")], text=True)
    for addr, name in [(NVM, "linker_nvm_begin"), (0x7e000, "linker_nvm_end")]:
        require(re.search(fr"^{addr:08x} \w {name}$", symbols, re.M), name)
    for name in ("sli_cpc_security_command", "hci_cpc_thread", "otPlatRadioGetRssi"):
        require(name in symbols, name)
    app = base.with_suffix(".bin").read_bytes()
    require(b"SL-OPENTHREAD/2.7.3.0_" in app, "unexpected OpenThread version")
    image = encode(app)
    require(zlib.crc32(image) == 0x2144df1c, "GBL CRC")
    out = Path("artifacts")
    out.mkdir(exist_ok=True)
    name = "sbe1v1k-mg21-512-cpc6.gbl"
    (out / name).write_bytes(image)
    (out / "SHA256SUMS").write_text(hashlib.sha256(image).hexdigest() + "  " + name + "\n")
    (out / "sections.txt").write_bytes(subprocess.check_output(
        ["arm-none-eabi-size", "-A", base.with_suffix(".out")]))


if __name__ == "__main__":
    if sys.argv[1:] == ["configure"]:
        configure()
    elif sys.argv[1:] == ["package"]:
        package()
    elif len(sys.argv) == 3 and sys.argv[1] == "audit-stock":
        audit_stock(sys.argv[2])
    else:
        sys.exit("Expected configure, package, or audit-stock FILE")
