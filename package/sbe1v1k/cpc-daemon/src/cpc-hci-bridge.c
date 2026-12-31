// SPDX-License-Identifier: MIT
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <linux/tty.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <termios.h>
#include <unistd.h>
#include <sl_cpc.h>

#define HCIUARTSETPROTO _IOW('U', 200, int)
#define HCI_UART_H4 0

static void secondary_reset(void)
{
	/* procd will reopen both the endpoint and the controller. */
	_exit(1);
}

/* A PTY is a byte stream. CPC expects one complete H4 packet per write. */
static size_t packet_size(const uint8_t *p, size_t n)
{
	if (n < 4)
		return 0;
	switch (p[0]) {
	case 1: /* command */
	case 3: /* SCO */
		return 4 + p[3];
	case 2: /* ACL */
	case 5: /* ISO */
		if (n < 5)
			return 0;
		return 5 + p[3] + ((p[4] & (p[0] == 5 ? 0x3f : 0xff)) << 8);
	default:
		return SIZE_MAX;
	}
}

static int bridge(int master, int fd, cpc_endpoint_t ep)
{
	struct pollfd fds[] = {{master, POLLIN, 0}, {fd, POLLIN, 0}};
	uint8_t tx[SL_CPC_READ_MINIMUM_SIZE], rx[SL_CPC_READ_MINIMUM_SIZE];
	size_t used = 0;

	for (;;) {
		if (poll(fds, 2, -1) < 0) {
			if (errno == EINTR)
				continue;
			return -1;
		}
		if ((fds[0].revents | fds[1].revents) & (POLLERR | POLLHUP | POLLNVAL))
			return -1;
		if (fds[1].revents & POLLIN) {
			ssize_t n = cpc_read_endpoint(ep, rx, sizeof(rx), 0);
			if (n <= 0)
				return -1;
			for (ssize_t off = 0; off < n;) {
				ssize_t sent = write(master, rx + off, n - off);
				if (sent <= 0)
					return -1;
				off += sent;
			}
		}
		if (fds[0].revents & POLLIN) {
			ssize_t n = read(master, tx + used, sizeof(tx) - used);
			if (n <= 0)
				return -1;
			used += n;
			while (used) {
				size_t len = packet_size(tx, used);
				if (len > sizeof(tx))
					return -1;
				if (!len || used < len)
					break;
				if (cpc_write_endpoint(ep, tx, len, 0) != (ssize_t)len)
					return -1;
				used -= len;
				memmove(tx, tx + len, used);
			}
		}
	}
}

int main(void)
{
	cpc_handle_t handle;
	cpc_endpoint_t ep;
	struct termios tty;
	int discipline = N_HCI;
	int ret = cpc_init(&handle, "cpcd_0", false, secondary_reset);
	if (ret == 0)
		ret = cpc_open_endpoint(handle, &ep, SL_CPC_ENDPOINT_BLUETOOTH_RCP, 1);
	if (ret < 0) {
		fprintf(stderr, "Bluetooth CPC endpoint: %s\n", strerror(-ret));
		return 1;
	}

	int master = posix_openpt(O_RDWR | O_NOCTTY);
	if (master < 0 || grantpt(master) || unlockpt(master))
		goto fail;
	char *name = ptsname(master);
	if (!name)
		goto fail;
	int slave = open(name, O_RDWR | O_NOCTTY);
	if (slave < 0 || tcgetattr(slave, &tty))
		goto fail;
	cfmakeraw(&tty);
	tty.c_cflag |= CLOCAL | CREAD;
	if (tcsetattr(slave, TCSANOW, &tty) ||
	    ioctl(slave, TIOCSETD, &discipline) ||
	    ioctl(slave, HCIUARTSETPROTO, HCI_UART_H4))
		goto fail;

	bridge(master, ret, ep);
	fprintf(stderr, "Bluetooth CPC/H4 transport stopped\n");
	return 1;
fail:
	perror("HCI UART setup");
	return 1;
}
