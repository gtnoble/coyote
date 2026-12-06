/* Native pipe I/O for the shell executor; deadlines and policy stay in Ada. */
#ifndef COYOTE_SHELL_IO_H
#define COYOTE_SHELL_IO_H

#include <stddef.h>

int coyote_shell_nonblocking(int fd);
int coyote_shell_poll_streams(int output, int error_output, int input,
                              int timeout_ms);
int coyote_shell_read(int fd, void *buffer, size_t size);
int coyote_shell_write(int fd, const void *buffer, size_t size);

int coyote_shell_private_directory(const char *path);

#endif
