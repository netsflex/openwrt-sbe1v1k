#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Run the production serial protocol against a simulated Gecko peer."""
from binascii import crc_hqx
from pathlib import Path
import socket
import subprocess
import sys

src = Path(sys.argv[1])
Path("peer.c").write_text(r'''
#include "xmodem.h"
int main(void)
{
    uint8_t input[262096];
    for (size_t i = 0; i < sizeof(input); ++i)
        input[i] = (uint8_t)i;
    return gecko_prompt(0) || gecko_upload(0, input, sizeof(input));
}
''')
subprocess.run(["cc", "-Wall", "-Wextra", "-Werror", "-I", str(src), "peer.c", "-o", "peer"], check=True)
menu = b"\r\nGecko Bootloader v2.02.02\r\n1. upload gbl\r\n2. run\r\nBL > "
data = (bytes(range(256)) * 1024)[:262096]


def receive(s, size):
    buf = bytearray()
    while len(buf) < size:
        part = s.recv(size - len(buf))
        assert part, "early EOF"
        buf.extend(part)
    return bytes(buf)


def simulate(case):
    host, device = socket.socketpair()
    with host, device, subprocess.Popen(["./peer"], stdin=host, stderr=subprocess.PIPE) as proc:
        host.close()
        device.settimeout(4)
        assert receive(device, 1) == b"\n"
        if case == "wrong-menu":
            device.sendall(b"unknown BL > ")
            assert receive(device, 1) == b"\n"
            device.shutdown(socket.SHUT_WR)
        else:
            device.sendall(menu)
            assert receive(device, 1) == b"1"
            device.sendall(b"C")
            for i in range(0, len(data), 128):
                seq = (i // 128 + 1) % 256
                part = data[i:i+128].ljust(128, b"\x1a")
                frame = bytes([1, seq, 255-seq]) + part + crc_hqx(part, 0).to_bytes(2, "big")
                assert receive(device, 133) == frame
                if case == "cancel":
                    device.sendall(b"\x18")
                    break
                if i == 128:
                    device.sendall(b"\x15")
                    assert receive(device, 133) == frame
                device.sendall(b"\x06")
            else:
                assert receive(device, 1) == b"\x04"
                device.sendall(b"\x06" + (b"Serial upload complete" if case == "success" else b"Serial upload aborted") + menu)
        assert proc.wait(timeout=4) == (0 if case == "success" else 1), case


for scenario in ("wrong-menu", "cancel", "aborted", "success"):
    simulate(scenario)
print("PASS Gecko handshake, CRC, padding, sequence wrap, NAK, cancellation and upload status")
