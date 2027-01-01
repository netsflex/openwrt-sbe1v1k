// SPDX-License-Identifier: GPL-2.0-only
// Only the application-only GBL layout produced by board.py and the stock RCP.
#define _GNU_SOURCE
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#ifndef CHECK_ONLY
#include <fcntl.h>
#include <linux/gpio.h>
#include <sys/ioctl.h>
#include <unistd.h>
#endif

#define BASE 0x4000u
#define NVM 0x74000u
static unsigned char image[NVM - BASE + 77];

static uint32_t le(const unsigned char *p)
{
	return (uint32_t)p[0] | (uint32_t)p[1] << 8 |
	       (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
}

static int valid(size_t n)
{
	static const unsigned char magic[] = {
		0x13,0xb7,0x79,0xfa,0xc9,0x25,0xdd,0xb7,
		0xad,0xf3,0xcf,0xe0,0xf1,0xb6,0x14,0xb8
	};
	const unsigned char *b = image, *app = b + 64;
	if (n < 140 || n >= sizeof(image) || n % 4 ||
	    le(b) != 0x03a617eb || le(b+4) != 8 || le(b+8) != 0x03000000 ||
	    le(b+12) || le(b+16) != 0xf40a0af4 || le(b+20) != 28 ||
	    le(b+24) != 0x22 || le(b+52) != 0xfd0303fd ||
	    le(b+56) != n-72 || le(b+60) != BASE ||
	    le(b+n-12) != 0xfc0404fc || le(b+n-8) != 4)
		return 0;

	size_t len = n-76;
	uint32_t props = le(app+52) - BASE;
	if (props > len-56 || memcmp(app+props, magic, sizeof(magic)) ||
	    le(app+props+20) || memcmp(app+props+28, b+24, 28) ||
	    le(app) < 0x20000000 || le(app) > 0x20010000 ||
	    !(le(app+4) & 1) || le(app+4)-BASE >= len)
		return 0;

	unsigned records = 0;
	for (size_t i = 0; i+28 <= len; i+=4) {
		const unsigned char *r = app+i;
		if (le(r) == NVM && le(r+4) == 40960 && le(r+12) == 200 &&
		    le(r+16) == 254 && le(r+20) == 0)
			records++;
	}
	uint32_t crc = UINT32_MAX;
	for (size_t i = 0; i < n; i++) {
		crc ^= b[i];
		for (int k = 0; k < 8; k++)
			crc = (crc >> 1) ^ ((crc & 1) ? 0xedb88320u : 0);
	}
	return records == 1 && ~crc == 0x2144df1cu;
}

#ifndef CHECK_ONLY
#include <termios.h>
#include "xmodem.h"

static int pulse_reset(int fd, int boot)
{
	struct gpio_v2_line_values v = { .mask = 3, .bits = boot ? 1u : 3u };
	if (ioctl(fd, GPIO_V2_LINE_SET_VALUES_IOCTL, &v))
		return -1;
	sleep(1);
	v.bits &= ~1u;
	if (ioctl(fd, GPIO_V2_LINE_SET_VALUES_IOCTL, &v))
		return -1;
	sleep(1);
	v.bits |= 1;
	if (ioctl(fd, GPIO_V2_LINE_SET_VALUES_IOCTL, &v))
		return -1;
	sleep(2);
	return 0;
}

static int flash(size_t len)
{
	char board[64];
	FILE *name = fopen("/tmp/sysinfo/board_name", "r");
	if (!name || !fgets(board, sizeof(board), name) || strcmp(board, "askey,sbe1v1k\n"))
		return 1;
	fclose(name);
	FILE *profile = fopen("/etc/cpcd/rcp-profile", "r");
	if (!profile || !fgets(board, sizeof(board), profile) || strcmp(board, "pending\n"))
		return 1;
	fclose(profile);

	int uart = open("/dev/ttyMSM2", O_RDWR | O_NOCTTY | O_NONBLOCK | O_CLOEXEC);
	struct termios t;
	if (uart < 0 || ioctl(uart, TIOCEXCL) || tcgetattr(uart, &t))
		return 1;
	cfmakeraw(&t);
	t.c_cflag |= CLOCAL | CREAD | CRTSCTS;
	t.c_cflag &= ~HUPCL;
	t.c_iflag &= ~(IXON | IXOFF | IXANY);
	t.c_cc[VMIN] = t.c_cc[VTIME] = 0;
	if (cfsetispeed(&t, B115200) || cfsetospeed(&t, B115200) ||
	    tcsetattr(uart, TCSANOW, &t) || tcflush(uart, TCIOFLUSH) ||
	    fcntl(uart, F_SETFL, 0))
		return 1;

	// Acquire RESET and BOOT high, then hold BOOT low across RESET.
	struct gpio_v2_line_request req = {
		.offsets = {42, 64}, .consumer = "sbe1v1k-rcp", .num_lines = 2,
		.config = {
			.flags = GPIO_V2_LINE_FLAG_OUTPUT, .num_attrs = 1,
			.attrs = {{ .attr.id = GPIO_V2_LINE_ATTR_ID_OUTPUT_VALUES,
				    .attr.values = 3, .mask = 3 }},
		},
	};
	struct gpiochip_info chip = {0};
	int fd = open("/dev/gpiochip0", O_RDONLY | O_CLOEXEC);
	if (fd < 0 || ioctl(fd, GPIO_GET_CHIPINFO_IOCTL, &chip) ||
	    chip.lines != 65 || strcmp(chip.label, "1000000.pinctrl") ||
	    ioctl(fd, GPIO_V2_GET_LINE_IOCTL, &req))
		return 1;

	struct gpio_v2_line_values high = { .mask = 3, .bits = 3 };
	int failed = pulse_reset(req.fd, 1) || gecko_prompt(uart);
	if (ioctl(req.fd, GPIO_V2_LINE_SET_VALUES_IOCTL, &high) || failed) {
		fprintf(stderr, "No confirmed Gecko upload menu or GPIO error\n");
		return 1;
	}
	if (gecko_upload(uart, image, len)) {
		fprintf(stderr, "No confirmed serial upload, leaving bootloader running\n");
		return 1;
	}
	puts("Serial upload complete, resetting into application");
	return pulse_reset(req.fd, 0) != 0;
}
#endif

int main(int argc, char **argv)
{
	if (argc != 3)
		return 2;
	FILE *file = fopen(argv[2], "rb");
	if (!file)
		return 1;
	size_t n = fread(image, 1, sizeof(image), file);
	if (ferror(file) || !valid(n)) {
		fprintf(stderr, "Invalid MG21 application or NVM3 layout\n");
		return 1;
	}
	fclose(file);
	if (!strcmp(argv[1], "check-v6")) {
		static const char version[] = "SL-OPENTHREAD/2.7.3.0_GitHub-fb0446f53";
		return !memmem(image, n, version, sizeof(version)-1);
	}
	if (!strcmp(argv[1], "check"))
		return 0;
#ifndef CHECK_ONLY
	if (!strcmp(argv[1], "flash"))
		return flash(n);
#endif
	return 2;
}
