/* Session-owned raw tool capture lifecycle. Callers hold the session guard. */
#define _GNU_SOURCE
#define _FILE_OFFSET_BITS 64
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>

static int private_dir_at(int parent, const char *path)
{
    struct stat st;
    int fd = openat(parent, path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (fd >= 0 && (fstat(fd, &st) < 0 || st.st_uid != geteuid() ||
                    (st.st_mode & 077) != 0)) {
        close(fd);
        errno = EACCES;
        return -1;
    }
    return fd;
}

int coyote_shell_private_directory(const char *path)
{
    int fd, parent, result;
    const char *leaf = strrchr(path, '/');
    if (leaf == NULL || leaf == path)
        return -1;
    char *dir = strndup(path, (size_t)(leaf - path));
    if (dir == NULL)
        return -1;
    parent = open(dir, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    free(dir);
    if (parent < 0)
        return -1;
    ++leaf;
    if (mkdirat(parent, leaf, 0700) < 0 && errno != EEXIST) {
        close(parent);
        return -1;
    }
    fd = private_dir_at(parent, leaf);
    result = fd < 0 ? -1 : close(fd);
    if (result == 0)
        result = fsync(parent);
    close(parent);
    return result;
}

static int uuid(const char *s)
{
    if (strlen(s) != 36)
        return 0;
    for (int i = 0; i < 36; ++i) {
        if (i == 8 || i == 13 || i == 18 || i == 23) {
            if (s[i] != '-')
                return 0;
        } else if (!strchr("0123456789abcdef", s[i]))
            return 0;
    }
    return 1;
}

static int stream_name(const char *s)
{
    return strcmp(s, "stdout.txt") == 0 || strcmp(s, "stderr.txt") == 0;
}

/* Both directories are private and located by the caller, not by tool text. */
int coyote_tool_archive_copy(const char *source, const char *target,
                             const char *id, const char *name)
{
    int src = -1, dst = -1, in = -1, out = -1, call = -1, result = -1;
    struct stat st;
    char buffer[65536];
    ssize_t n;
    if (!uuid(id) || !stream_name(name))
        return -1;
    src = private_dir_at(AT_FDCWD, source);
    dst = private_dir_at(AT_FDCWD, target);
    if (src < 0 || dst < 0)
        goto done;
    call = private_dir_at(src, id);
    if (call < 0)
        goto done;
    in = openat(call, name, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK);
    if (in < 0 || fstat(in, &st) < 0 || !S_ISREG(st.st_mode) ||
        st.st_uid != geteuid() || (st.st_mode & 077) != 0)
        goto done;
    close(call);
    call = -1;
    if (mkdirat(dst, id, 0700) < 0 && errno != EEXIST)
        goto done;
    call = private_dir_at(dst, id);
    if (call < 0)
        goto done;
    out = openat(call, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC,
                 0600);
    if (out < 0) {
        /* The same retained reference may occur more than once. */
        if (errno == EEXIST && fstatat(call, name, &st, AT_SYMLINK_NOFOLLOW) == 0 &&
            S_ISREG(st.st_mode) && st.st_uid == geteuid() && (st.st_mode & 077) == 0)
            result = 0;
        goto done;
    }
    for (;;) {
        do n = read(in, buffer, sizeof buffer); while (n < 0 && errno == EINTR);
        if (n <= 0)
            break;
        for (ssize_t off = 0; off < n;) {
            ssize_t w = write(out, buffer + off, (size_t)(n - off));
            if (w < 0 && errno == EINTR)
                continue;
            if (w <= 0)
                goto done;
            off += w;
        }
    }
    if (n == 0 && fsync(out) == 0 && fsync(call) == 0 && fsync(dst) == 0)
        result = 0;
done:
    if (out >= 0) {
        if (close(out) < 0)
            result = -1;
        if (result < 0)
            (void)unlinkat(call, name, 0);
    }
    if (in >= 0) close(in);
    if (call >= 0) close(call);
    if (dst >= 0) close(dst);
    if (src >= 0) close(src);
    return result;
}

/* Recognize only Coyote's fixed one-level layout, including crash stages. */
static int remove_call(int root, const char *id)
{
    int fd = private_dir_at(root, id), result = 0;
    struct dirent *entry;
    DIR *dir;
    if (fd < 0)
        return -1;
    dir = fdopendir(fd);
    if (dir == NULL) {
        close(fd);
        return -1;
    }
    for (;;) {
        struct stat st;
        errno = 0;
        entry = readdir(dir);
        if (entry == NULL) {
            if (errno != 0) result = -1;
            break;
        }
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0)
            continue;
        if ((!stream_name(entry->d_name) &&
             !(strncmp(entry->d_name, ".coyote-session-", sizeof ".coyote-session-" - 1) == 0 &&
               strlen(entry->d_name) == sizeof ".coyote-session-" + 5)) ||
            fstatat(fd, entry->d_name, &st, AT_SYMLINK_NOFOLLOW) < 0 ||
            !S_ISREG(st.st_mode) || st.st_uid != geteuid() ||
            unlinkat(fd, entry->d_name, 0) < 0)
            result = -1;
    }
    closedir(dir);
    if (result == 0 && unlinkat(root, id, AT_REMOVEDIR) < 0)
        result = -1;
    return result;
}

int coyote_tool_archive_remove(const char *path)
{
    int fd = private_dir_at(AT_FDCWD, path), result = 0;
    struct dirent *entry;
    DIR *dir;
    if (fd < 0)
        return errno == ENOENT ? 0 : -1;
    dir = fdopendir(fd);
    if (dir == NULL) {
        close(fd);
        return -1;
    }
    for (;;) {
        errno = 0;
        entry = readdir(dir);
        if (entry == NULL) {
            if (errno != 0) result = -1;
            break;
        }
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0)
            continue;
        if (!uuid(entry->d_name) || remove_call(fd, entry->d_name) < 0)
            result = -1;
    }
    closedir(dir);
    if (result == 0 && rmdir(path) < 0)
        result = -1;
    return result;
}
