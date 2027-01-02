// SPDX-License-Identifier: GPL-2.0-only
// Exercise the real PTY helper with a simulated SDK exec, no radio required.
#define _GNU_SOURCE
#undef NDEBUG  // Keep the test operations active with optimizing cross-compilers.
#include <assert.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include "zigbeed-pty.h"

int main(int argc, char **argv)
{
	const char *link = "ttyZigbeeNCP";
	unsigned char data[3] = {0x13, 0x0d, 0xff}, buf[3];
	struct stat st;
	int master, client;

	alarm(5);
	if (argc == 1) {
		assert(!unsetenv("ZIGBEED_PTY"));
		assert(!symlink("/proc/0/fd/0", link));
		master = zigbeed_open_pty(link);
		assert(master >= 0);
		client = open(link, O_RDWR | O_NOCTTY);
		assert(client >= 0 && !fstat(client, &st));
		assert((st.st_mode & 0777) == 0600);
		assert(write(client, data, sizeof(data)) == sizeof(data));
		char fd[20];
		snprintf(fd, sizeof(fd), "%d", client);
		execl(argv[0], argv[0], fd, (char *)NULL);
		return 1;
	}

	assert(argc == 2);
	client = atoi(argv[1]);
	master = zigbeed_open_pty(link);
	assert(master >= 0);
	assert(read(master, buf, sizeof(buf)) == sizeof(buf));
	assert(!memcmp(buf, data, sizeof(data)));
	assert(write(master, data, sizeof(data)) == sizeof(data));
	assert(read(client, buf, sizeof(buf)) == sizeof(buf));
	assert(!memcmp(buf, data, sizeof(data)));
	assert(!unlink(link));
	puts("PASS Zigbeed PTY byte transparency and client continuity across ASH reset");
	return 0;
}
