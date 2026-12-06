/* Inject ENOSPC only on tool archive stages in an isolated test process. */
#define _GNU_SOURCE
#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <string.h>
#include <sys/syscall.h>
#include <unistd.h>

ssize_t write(int fd, const void *buffer, size_t size)
{
    char link[64], path[PATH_MAX];
    (void)snprintf(link, sizeof link, "/proc/self/fd/%d", fd);
    const ssize_t n = readlink(link, path, sizeof path - 1);
    if (n > 0) {
        path[n] = '\0';
        if (strstr(path, ".tool-results/") &&
            strstr(path, "/.coyote-session-")) {
            errno = ENOSPC;
            return -1;
        }
    }
    return (ssize_t)syscall(SYS_write, fd, buffer, size);
}
