// SPDX-License-Identifier: MIT
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <sl_cpc.h>

static void secondary_reset(void)
{
	/* procd will reopen both the endpoint and the controller. */
	_exit(1);
}

static int register_controller(int vhci)
{
	/* Linux VHCI create request and reply: vendor type, opcode, LE16 id. */
	static const uint8_t create[] = {0xff, 0x00};
	uint8_t reply[4];

	if (write(vhci, create, sizeof(create)) != sizeof(create))
		return -1;
	if (read(vhci, reply, sizeof(reply)) != sizeof(reply) ||
	    memcmp(reply, create, sizeof(create)) != 0)
		return -1;
	return 0;
}

static int bridge(int vhci, int fd, cpc_endpoint_t ep)
{
	struct pollfd fds[] = {{vhci, POLLIN, 0}, {fd, POLLIN, 0}};
	uint8_t packet[SL_CPC_READ_MINIMUM_SIZE];

	/* Each side preserves H4 packet boundaries. Never retry a partial
	 * packet as a second write or forward VHCI control packets to CPC. */
	for (;;) {
		if (poll(fds, 2, -1) < 0) {
			if (errno == EINTR)
				continue;
			return -1;
		}
		if ((fds[0].revents | fds[1].revents) & (POLLERR | POLLHUP | POLLNVAL))
			return -1;
		if (fds[1].revents & POLLIN) {
			ssize_t n = cpc_read_endpoint(ep, packet, sizeof(packet), 0);
			if (n < 2 || packet[0] == 0xff || write(vhci, packet, n) != n)
				return -1;
		}
		if (fds[0].revents & POLLIN) {
			ssize_t n = read(vhci, packet, sizeof(packet));
			if (n < 2 || packet[0] == 0xff || cpc_write_endpoint(ep, packet, n, 0) != n)
				return -1;
		}
	}
}

int main(void)
{
	cpc_handle_t handle;
	cpc_endpoint_t ep;
	int ret = cpc_init(&handle, "cpcd_0", false, secondary_reset);
	if (ret == 0)
		ret = cpc_open_endpoint(handle, &ep, SL_CPC_ENDPOINT_BLUETOOTH_RCP, 1);
	if (ret < 0) {
		fprintf(stderr, "Bluetooth CPC endpoint: %s\n", strerror(-ret));
		return 1;
	}

	int vhci = open("/dev/vhci", O_RDWR | O_CLOEXEC);
	if (vhci < 0 || register_controller(vhci) < 0) {
		fprintf(stderr, "VHCI controller setup failed\n");
		return 1;
	}

	bridge(vhci, ret, ep);
	fprintf(stderr, "Bluetooth CPC/VHCI transport stopped\n");
	return 1;
}
