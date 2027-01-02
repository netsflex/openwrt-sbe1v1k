/* SPDX-License-Identifier: Zlib */
/* One local PTY owned by Zigbeed. No serial forwarder or TCP listener. */
#include <fcntl.h>
#include <pty.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>

static int zigbeed_open_pty(const char *path)
{
    int master, slave;
    char pair[32], target[64];
    struct termios mode;
    struct stat st;
    const char *inherited = getenv("ZIGBEED_PTY");

    /* ASH RESET re-execs the SDK main loop. Keep the same terminal open
     * so a connected host receives RSTACK on its existing file descriptor. */
    if (inherited) {
        if (sscanf(inherited, "%d,%d", &master, &slave) != 2 ||
            !isatty(master) || !isatty(slave))
            return -1;
        return master;
    }

    if (openpty(&master, &slave, NULL, NULL, NULL) < 0 ||
        fchmod(slave, 0600) || tcgetattr(slave, &mode))
        return -1;
    cfmakeraw(&mode);
    if (tcsetattr(slave, TCSANOW, &mode) ||
        fcntl(master, F_SETFD, 0) || fcntl(slave, F_SETFD, 0))
        return -1;
    snprintf(pair, sizeof(pair), "%d,%d", master, slave);
    if (setenv("ZIGBEED_PTY", pair, 1))
        return -1;

    /* Refer to the owner's slave, not a reusable /dev/pts number. */
    snprintf(target, sizeof(target), "/proc/%ld/fd/%d", (long)getpid(), slave);
    if (lstat(path, &st) == 0 && S_ISLNK(st.st_mode) && unlink(path))
        return -1;
    if (symlink(target, path))
        return -1;
    return master;
}
