// SPDX-License-Identifier: GPL-2.0-only
// Gecko serial menu and XMODEM-CRC. Caller owns the overall transfer timeout.
#ifndef SBE1V1K_XMODEM_H
#define SBE1V1K_XMODEM_H
#include <errno.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static int send_bytes(int fd, const uint8_t *p, size_t left)
{
	while (left) {
		ssize_t n = write(fd, p, left);
		if (n < 0 && errno == EINTR)
			continue;
		if (n <= 0)
			return -1;
		p += n;
		left -= n;
	}
	return 0;
}

static int read_byte(int fd, int ms)
{
	struct pollfd p = { .fd = fd, .events = POLLIN };
	uint8_t b;
	if (poll(&p, 1, ms) != 1 || !(p.revents & POLLIN) || read(fd, &b, 1) != 1)
		return -1;
	return b;
}

static int gecko_prompt(int fd)
{
	for (int i = 0; i < 5; i++) {
		char menu[1025] = {0};
		size_t n = 0;
		if (send_bytes(fd, (const uint8_t *)"\n", 1))
			return -1;
		while (n < sizeof(menu)-1) {
			int c = read_byte(fd, 400);
			if (c < 0)
				break;
			if (c >= 32 && c < 127)
				menu[n++] = c;
		}
		if (strstr(menu, "Gecko Bootloader") && strstr(menu, "1. upload gbl") &&
		    strstr(menu, "BL >"))
			return 0;
	}
	return -1;
}

static int gecko_upload(int fd, const uint8_t *data, size_t len)
{
	enum { SOH = 1, EOT = 4, ACK = 6, NAK = 21, CAN = 24 };
	if (send_bytes(fd, (const uint8_t *)"1", 1))
		return -1;
	int ready = 0;
	for (int i = 0; i < 100; i++) {
		int c = read_byte(fd, 500);
		if (c == CAN)
			return -1;
		if (c == 'C') {
			ready = 1;
			break;
		}
	}
	if (!ready)
		return -1;

	for (size_t pos = 0; pos < len; pos += 128) {
		uint8_t seq = (uint8_t)(pos / 128 + 1);
		uint8_t block[133] = { SOH, seq, (uint8_t)~seq };
		memset(block+3, 0x1a, 128);
		memcpy(block+3, data+pos, len-pos < 128 ? len-pos : 128);
		uint16_t crc = 0;
		for (int j = 3; j < 131; j++) {
			crc ^= (uint16_t)block[j] << 8;
			for (int k = 0; k < 8; k++)
				crc = (crc << 1) ^ ((crc & 0x8000) ? 0x1021 : 0);
		}
		block[131] = crc >> 8;
		block[132] = crc;
		for (int attempt = 0; ; attempt++) {
			if (send_bytes(fd, block, sizeof(block)))
				return -1;
			int c = read_byte(fd, 6000);
			if (c == ACK)
				break;
			if (attempt == 5 || (c != NAK && !(pos == 0 && c == 'C'))) {
				fprintf(stderr, "Transfer stopped at block %zu, response %d\n", pos/128+1, c);
				return -1;
			}
		}
	}

	uint8_t end = EOT;
	if (send_bytes(fd, &end, 1))
		return -1;
	char message[1025] = {0};
	for (size_t i = 0; i < sizeof(message)-1; i++) {
		int c = read_byte(fd, 10000);
		if (c < 0 || c == CAN)
			return -1;
		message[i] = c >= 32 && c < 127 ? c : '\n';
		if (strstr(message, "BL >"))
			return strstr(message, "Serial upload complete") ? 0 : -1;
	}
	return -1;
}
#endif
