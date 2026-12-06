/* Validate host device nodes without opening the driver. */
#define _XOPEN_SOURCE 700
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

int coyote_sandbox_is_character_device(const char *path)
{
    struct stat info;
    uid_t dev_owner;
    char *resolved;
    int valid = 0;

    if (strncmp(path, "/dev/", 5) != 0)
        return 0;
    resolved = realpath(path, NULL);
    if (!resolved)
        return 0;
    if (strcmp(path, resolved) != 0 || lstat(resolved, &info) != 0
        || !S_ISCHR(info.st_mode))
        goto done;

    /* bwrap takes a path, not a pinned device fd. Reject aliases and
       parent directories below /dev that unrelated users could rewrite. */
    if (lstat("/dev", &info) != 0 || !S_ISDIR(info.st_mode)
        || (info.st_mode & (S_IWGRP | S_IWOTH)))
        goto done;
    dev_owner = info.st_uid;
    for (char *slash = strchr(resolved + 5, '/'); slash;
         slash = strchr(slash + 1, '/')) {
        *slash = '\0';
        int ok = lstat(resolved, &info) == 0 && S_ISDIR(info.st_mode)
              && info.st_uid == dev_owner
              && !(info.st_mode & (S_IWGRP | S_IWOTH));
        *slash = '/';
        if (!ok)
            goto done;
    }
    valid = 1;
done:
    free(resolved);
    return valid;
}
