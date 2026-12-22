/* SDL-owned layouts and callback storage for Coyote_Dictation_Capture. */
#define _GNU_SOURCE
#define _FILE_OFFSET_BITS 64
#include <SDL2/SDL.h>
#include <errno.h>
#include <fcntl.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#if !SDL_VERSION_ATLEAST(2, 24, 0)
#error SDL2 2.24 or later is required
#endif
#if ATOMIC_INT_LOCK_FREE != 2 || ATOMIC_LLONG_LOCK_FREE != 2
#error Capture requires lock-free integer atomics
#endif

#define PCM_MAX ((UINT64_C(0xffffffff) - 36) & ~UINT64_C(1))
enum { RATE = 16000, STARTUP_MS = 2000, STALL_MS = 1000,
       CAPACITY = 1 << 18, HEADER = 44 };
enum { OPEN_OK, OPEN_NO_SOURCE, OPEN_AMBIGUOUS, OPEN_FAILED };
enum { WAITING, RECORDING, STALLED, LIMIT, INVALID, OVERFLOW };

struct capture_buffer {
    atomic_uint armed, fault;
    atomic_ullong head, tail, last_ms;
    Uint64 started;
    int fd;
    unsigned char pcm[CAPACITY];
};

static void SDLCALL capture(void *userdata, Uint8 *stream, int length)
{
    struct capture_buffer *b = userdata;
    if (!atomic_load(&b->armed) || atomic_load(&b->fault))
        return;
    uint64_t head = atomic_load(&b->head);
    if (head == PCM_MAX)
        return;
    if (length <= 0 || length % 2 || !stream) {
        atomic_store(&b->fault, INVALID);
        return;
    }
    uint64_t now = SDL_GetTicks64();
    if ((!head && now - b->started >= STARTUP_MS) ||
        (head && now - atomic_load(&b->last_ms) >= STALL_MS)) {
        atomic_store(&b->fault, STALLED);
        return;
    }
    unsigned int count = (unsigned int)length;
    if (count > PCM_MAX - head)
        count = (unsigned int)(PCM_MAX - head);
    if (count > CAPACITY - (head - atomic_load(&b->tail))) {
        atomic_store(&b->fault, OVERFLOW);
        return;
    }
    unsigned int pos = head % CAPACITY;
    unsigned int first = count < CAPACITY - pos ? count : CAPACITY - pos;
    memcpy(b->pcm + pos, stream, first);
    memcpy(b->pcm, stream + first, count - first);
    atomic_store(&b->last_ms, now);
    atomic_store(&b->head, head + count);
}

void *coyote_capture_new(void)
{
    struct capture_buffer *b = malloc(sizeof *b);
    if (!b)
        return NULL;
    /* Open before arming. Neither sessions nor logs get an audio path. */
    b->fd = open("/tmp", O_TMPFILE | O_EXCL | O_RDWR | O_CLOEXEC, 0600);
    if (b->fd < 0) {
        char path[] = "/tmp/coyote-dictation-XXXXXX";
        b->fd = mkostemp(path, O_CLOEXEC);
        if (b->fd >= 0 && unlink(path) < 0) {
            close(b->fd);
            b->fd = -1;
        }
    }
    if (b->fd < 0) {
        free(b);
        return NULL;
    }
    atomic_init(&b->armed, 0);
    atomic_init(&b->fault, 0);
    atomic_init(&b->head, 0);
    atomic_init(&b->tail, 0);
    atomic_init(&b->last_ms, 0);
    b->started = 0;
    return b;
}

void coyote_capture_free(void *handle)
{
    struct capture_buffer *b = handle;
    close(b->fd);
    free(b);
}

void coyote_capture_arm(void *handle)
{
    struct capture_buffer *b = handle;
    b->started = SDL_GetTicks64();
    atomic_store(&b->armed, 1);
}

void coyote_capture_disarm(void *handle)
{
    struct capture_buffer *b = handle;
    atomic_store(&b->armed, 0);
}

unsigned int coyote_capture_state(const void *handle)
{
    const struct capture_buffer *b = handle;
    /* Load the timestamp first; a concurrent newer timestamp must never
       make the elapsed subtraction wrap. */
    uint64_t head = atomic_load(&b->head), last = atomic_load(&b->last_ms);
    uint64_t now = SDL_GetTicks64();
    unsigned int fault = atomic_load(&b->fault);
    if (fault)
        return fault;
    if (head == PCM_MAX)
        return LIMIT;
    if (!head)
        return now - b->started < STARTUP_MS ? WAITING : STALLED;
    return now - last < STALL_MS ? RECORDING : STALLED;
}

static int write_at(int fd, const void *data, size_t size, uint64_t offset)
{
    const unsigned char *p = data;
    while (size) {
        ssize_t n = pwrite(fd, p, size, (off_t)offset);
        if (n < 0 && errno == EINTR)
            continue;
        if (n <= 0)
            return -1;
        p += n;
        size -= (size_t)n;
        offset += (uint64_t)n;
    }
    return 0;
}

int coyote_capture_drain(void *handle)
{
    struct capture_buffer *b = handle;
    uint64_t tail = atomic_load(&b->tail), head = atomic_load(&b->head);
    while (tail < head) {
        size_t pos = tail % CAPACITY, n = CAPACITY - pos;
        if (n > head - tail)
            n = (size_t)(head - tail);
        if (write_at(b->fd, b->pcm + pos, n, HEADER + tail) < 0)
            return -1;
        tail += n;
        atomic_store(&b->tail, tail);
    }
    return 0;
}

uint64_t coyote_capture_length(const void *handle)
{
    const struct capture_buffer *b = handle;
    return atomic_load(&b->tail);
}

int coyote_capture_header(void *handle, const void *header)
{
    const struct capture_buffer *b = handle;
    return write_at(b->fd, header, HEADER, 0);
}

int coyote_capture_read(const void *handle, void *dest, uint64_t offset,
                        unsigned int size)
{
    const struct capture_buffer *b = handle;
    unsigned char *p = dest;
    while (size) {
        ssize_t n = pread(b->fd, p, size, (off_t)offset);
        if (n < 0 && errno == EINTR)
            continue;
        if (n <= 0)
            return -1;
        p += n;
        size -= (unsigned int)n;
        offset += (uint64_t)n;
    }
    return 0;
}

/* Stage an export alongside the destination; publish only a complete file
   and never replace a file that already exists. */
int coyote_capture_export(const void *handle, const char *path,
                          int (*canceled)(void *), void *context)
{
    size_t len = strlen(path);
    const char *base = strrchr(path, '/');
    size_t dir_len = base ? (size_t)(base - path + 1) : 0;
    const char pattern[] = ".coyote-dictation-XXXXXX";
    char *stage = malloc(dir_len + sizeof pattern);
    int result = -1, fd;
    if (!stage || !len || (base && !base[1])) {
        free(stage);
        return -1;
    }
    memcpy(stage, path, dir_len);
    memcpy(stage + dir_len, pattern, sizeof pattern);
    fd = mkostemp(stage, O_CLOEXEC);
    if (fd >= 0) {
        unsigned char bytes[65536];
        uint64_t size = coyote_capture_length(handle) + HEADER;
        uint64_t offset = 0;
        while (offset < size && !canceled(context)) {
            unsigned int count = size - offset < sizeof bytes
                ? (unsigned int)(size - offset) : sizeof bytes;
            if (coyote_capture_read(handle, bytes, offset, count) < 0 ||
                write_at(fd, bytes, count, offset) < 0)
                break;
            offset += count;
        }
        if (close(fd) == 0 && offset == size && !canceled(context))
            result = link(stage, path);
        unlink(stage);
    }
    free(stage);
    return result;
}

#ifdef COYOTE_CAPTURE_TEST
/* The fake SDL calls this before any sample is emitted. Only the last
   sample is written; the preceding portion of the WAV is a sparse hole. */
void coyote_capture_seed_boundary(void *handle)
{
    struct capture_buffer *b = handle;
    atomic_store(&b->head, PCM_MAX - 2);
    atomic_store(&b->tail, PCM_MAX - 2);
    atomic_store(&b->last_ms, SDL_GetTicks64());
}
#endif

/* SDL's PulseAudio backend hides sink monitors by default and does not
 * migrate explicitly named streams. Refuse a configuration exporting
 * monitors. Device names are not unique, so establish an exact single
 * match before opening, never use the auto-selected NULL device. */
int coyote_capture_open(void *handle, Uint32 *device)
{
    SDL_AudioSpec preferred, actual;
    char *name = NULL;
    int matches = 0;
    int result = OPEN_NO_SOURCE;
    int devices;
    const char *driver = SDL_GetCurrentAudioDriver();

    *device = 0;
    if (!driver || strcmp(driver, "pulseaudio") ||
        SDL_GetHintBoolean(SDL_HINT_AUDIO_INCLUDE_MONITORS, SDL_FALSE)) {
        return result;
    }
    if (SDL_GetDefaultAudioInfo(&name, &preferred, 1) || !name || !*name) {
        goto done;
    }
    devices = SDL_GetNumAudioDevices(1);
    for (int i = 0; i < devices; ++i) {
        const char *candidate = SDL_GetAudioDeviceName(i, 1);
        if (!candidate) {
            goto done;
        }
        matches += strcmp(name, candidate) == 0;
    }
    if (matches != 1) {
        result = matches ? OPEN_AMBIGUOUS : OPEN_NO_SOURCE;
        goto done;
    }
    preferred = (SDL_AudioSpec){0};
    preferred.freq = RATE;
    preferred.format = AUDIO_S16LSB;
    preferred.channels = 1;
    preferred.samples = 512;
    preferred.callback = capture;
    preferred.userdata = handle;
    *device = SDL_OpenAudioDevice(name, 1, &preferred, &actual, 0);
    if (!*device) {
        result = OPEN_FAILED;
    } else if (actual.freq != RATE || actual.format != AUDIO_S16LSB ||
               actual.channels != 1) {
        /* Still paused. The Ada owner closes any returned device. */
        result = OPEN_FAILED;
    } else {
        result = OPEN_OK;
    }

done:
    SDL_free(name);
    return result;
}
