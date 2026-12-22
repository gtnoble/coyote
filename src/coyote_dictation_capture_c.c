/* SDL-owned layouts and callback storage for Coyote_Dictation_Capture. */
#include <SDL2/SDL.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#if !SDL_VERSION_ATLEAST(2, 24, 0)
#error SDL2 2.24 or later is required
#endif

#if ATOMIC_INT_LOCK_FREE != 2
#error Capture requires lock-free unsigned int atomics
#endif

enum { RATE = 16000, STARTUP_MS = 2000, STALL_MS = 1000, LIMIT_MS = 60000 };
enum { OPEN_OK, OPEN_NO_SOURCE, OPEN_AMBIGUOUS, OPEN_FAILED };
enum { WAITING, RECORDING, STALLED, LIMIT, INVALID };

struct capture_buffer {
    unsigned int capacity;
    atomic_uint armed;
    atomic_uint length;
    atomic_uint last_ms;
    atomic_uint fault;
    Uint32 started;
    unsigned char pcm[];
};

static Uint32 elapsed(const struct capture_buffer *buffer)
{
    /* The device is stopped well before one unsigned tick wrap. */
    return SDL_GetTicks() - buffer->started;
}

static void SDLCALL capture(void *userdata, Uint8 *stream, int length)
{
    struct capture_buffer *buffer = userdata;
    unsigned int used;
    Uint32 now;

    if (!atomic_load(&buffer->armed) || atomic_load(&buffer->fault)) {
        return;
    }
    if (length <= 0 || length % 2 || !stream) {
        atomic_store(&buffer->fault, INVALID);
        return;
    }
    now = elapsed(buffer);
    used = atomic_load(&buffer->length);
    if (now >= LIMIT_MS || (unsigned int)length >= buffer->capacity - used) {
        atomic_store(&buffer->fault, LIMIT);
        return;
    }
    /* Don't let a late callback conceal an earlier interruption. */
    if ((used == 0 && now >= STARTUP_MS) ||
        (used != 0 && now - atomic_load(&buffer->last_ms) >= STALL_MS)) {
        atomic_store(&buffer->fault, STALLED);
        return;
    }
    memcpy(buffer->pcm + used, stream, (size_t)length);
    atomic_store(&buffer->last_ms, now);
    atomic_store(&buffer->length, used + (unsigned int)length);
}

void *coyote_capture_new(unsigned int capacity)
{
    struct capture_buffer *buffer = malloc(sizeof *buffer + capacity);
    if (buffer) {
        buffer->capacity = capacity;
        atomic_init(&buffer->armed, 0);
        atomic_init(&buffer->length, 0);
        atomic_init(&buffer->last_ms, 0);
        atomic_init(&buffer->fault, 0);
        buffer->started = 0;
    }
    return buffer;
}

void coyote_capture_arm(void *handle)
{
    struct capture_buffer *buffer = handle;
    buffer->started = SDL_GetTicks();
    atomic_store(&buffer->armed, 1);
}

void coyote_capture_disarm(void *handle)
{
    struct capture_buffer *buffer = handle;
    atomic_store(&buffer->armed, 0);
}

unsigned int coyote_capture_state(const void *handle)
{
    const struct capture_buffer *buffer = handle;
    const unsigned int used = atomic_load(&buffer->length);
    const Uint32 last = atomic_load(&buffer->last_ms);
    const Uint32 now = elapsed(buffer);
    const unsigned int fault = atomic_load(&buffer->fault);

    if (fault) {
        return fault;
    }
    if (now >= LIMIT_MS) {
        return LIMIT;
    }
    if (!used) {
        return now < STARTUP_MS ? WAITING : STALLED;
    }
    return now - last < STALL_MS ? RECORDING : STALLED;
}

/* Called only after closing the SDL device, which joins its callback. */
unsigned int coyote_capture_length(const void *handle)
{
    const struct capture_buffer *buffer = handle;
    return atomic_load(&buffer->length);
}

unsigned int coyote_capture_copy(const void *handle, void *dest,
                                 unsigned int capacity)
{
    const struct capture_buffer *buffer = handle;
    const unsigned int used = atomic_load(&buffer->length);

    if (!dest || !used || used > capacity || atomic_load(&buffer->fault)) {
        return 0;
    }
    memcpy(dest, buffer->pcm, used);
    return used;
}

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
