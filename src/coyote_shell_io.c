/* Native pipe I/O for the shell executor; deadlines and policy stay in Ada. */
#define _POSIX_C_SOURCE 200809L
#include "coyote_shell_io.h"

#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <time.h>
#include <unistd.h>

enum { IO_ERROR = -1, IO_RETRY = -2 };
enum { STDOUT_READY = 1, STDERR_READY = 2, STDIN_READY = 4 };

int coyote_shell_nonblocking(int fd)
{
    int flags = fcntl(fd, F_GETFL);
    return flags < 0 ? -1 : fcntl(fd, F_SETFL, flags | O_NONBLOCK);
}

/* Wait on separate stdout and stderr pipes plus optional stdin.
   The result is a bit mask: 1 = stdout ready, 2 = stderr ready,
   4 = stdin writable.  Negative descriptors are ignored. */
int coyote_shell_poll_streams(int output, int error_output, int input,
                              int timeout_ms)
{
    struct pollfd fds[] = {
        {output, POLLIN, 0},
        {error_output, POLLIN, 0},
        {input, POLLOUT, 0}
    };
    int result = poll(fds, 3, timeout_ms);

    if (result < 0)
        return errno == EINTR ? 0 : IO_ERROR;
    if ((fds[0].revents | fds[1].revents | fds[2].revents) & POLLNVAL)
        return IO_ERROR;
    /* Read any buffered data before EOF (POLLHUP can accompany POLLIN).
       A broken input pipe is also ready: write will report EPIPE. */
    return (fds[0].revents ? STDOUT_READY : 0)
         | (fds[1].revents ? STDERR_READY : 0)
         | (fds[2].revents ? STDIN_READY : 0);
}

int coyote_shell_read(int fd, void *buffer, size_t size)
{
    ssize_t result = read(fd, buffer, size);
    if (result >= 0)
        return (int)result;
    return errno == EINTR || errno == EAGAIN ? IO_RETRY : IO_ERROR;
}

int coyote_shell_write(int fd, const void *buffer, size_t size)
{
    sigset_t blocked, previous, pending;
    const struct timespec no_wait = {0, 0};
    int already_pending;
    ssize_t result;
    int error;

    /* Do not change the disposition process-wide: other threads and future
       children should retain their SIGPIPE behavior. */
    sigemptyset(&blocked);
    sigaddset(&blocked, SIGPIPE);
    if (pthread_sigmask(SIG_BLOCK, &blocked, &previous) != 0)
        return IO_ERROR;
    if (sigpending(&pending) != 0) {
        pthread_sigmask(SIG_SETMASK, &previous, NULL);
        return IO_ERROR;
    }
    already_pending = sigismember(&pending, SIGPIPE);
    result = write(fd, buffer, size);
    error = result < 0 ? errno : 0;
    if (error == EPIPE && !already_pending) {
        while (sigtimedwait(&blocked, NULL, &no_wait) < 0 && errno == EINTR)
            continue;
    }
    if (pthread_sigmask(SIG_SETMASK, &previous, NULL) != 0)
        return IO_ERROR;
    if (error == 0)
        return (int)result;
    if (error == EPIPE)
        return 0;
    return error == EINTR || error == EAGAIN ? IO_RETRY : IO_ERROR;
}
