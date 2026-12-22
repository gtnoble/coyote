/* Fake all SDL calls used by the recorder; never open an audio device. */
#include <SDL2/SDL.h>
#include <assert.h>
#include <stdlib.h>
#include <string.h>

static int scenario, initialized, closed, locked;
static Uint32 now;
static SDL_AudioStatus status;
static SDL_AudioSpec spec;

void fake_reset(int mode)
{
    assert(!initialized && !status);
    scenario = mode;
    closed = 0;
    now = 0;
}

void fake_advance(Uint32 delta) { now += delta; }
int fake_closed(void) { return closed; }

void fake_emit(unsigned int size)
{
    static Uint8 samples[1920000];
    assert(status == SDL_AUDIO_PLAYING && size <= sizeof samples);
    samples[0] = 0x34;
    samples[1] = 0x12;
    spec.callback(spec.userdata, samples, (int)size);
}

void fake_disconnect(void) { status = SDL_AUDIO_STOPPED; }

int SDLCALL SDL_AudioInit(const char *driver)
{
    assert(!initialized && strcmp(driver, "pulseaudio") == 0);
    if (scenario == 1) {
        return -1;
    }
    initialized = 1;
    return 0;
}

const char *SDLCALL SDL_GetCurrentAudioDriver(void)
{
    return initialized ? "pulseaudio" : NULL;
}

void SDLCALL SDL_AudioQuit(void)
{
    assert(initialized && !status);
    initialized = 0;
}

SDL_bool SDLCALL SDL_GetHintBoolean(const char *name, SDL_bool fallback)
{
    assert(strcmp(name, SDL_HINT_AUDIO_INCLUDE_MONITORS) == 0);
    assert(fallback == SDL_FALSE);
    return scenario == 2 ? SDL_TRUE : SDL_FALSE;
}

int SDLCALL SDL_GetDefaultAudioInfo(char **name, SDL_AudioSpec *preferred,
                                    int input)
{
    assert(initialized && input == 1);
    if (scenario == 3) {
        return -1;
    }
    *name = malloc(sizeof "Fake microphone");
    assert(*name);
    memcpy(*name, "Fake microphone", sizeof "Fake microphone");
    *preferred = (SDL_AudioSpec){0};
    return 0;
}

void SDLCALL SDL_free(void *memory) { free(memory); }

int SDLCALL SDL_GetNumAudioDevices(int input)
{
    assert(input == 1);
    return scenario == 4 ? 2 : 1;
}

const char *SDLCALL SDL_GetAudioDeviceName(int index, int input)
{
    assert(input == 1 && index < SDL_GetNumAudioDevices(1));
    return scenario == 5 ? "Different input" : "Fake microphone";
}

SDL_AudioDeviceID SDLCALL SDL_OpenAudioDevice(const char *name, int input,
                                             const SDL_AudioSpec *desired,
                                             SDL_AudioSpec *obtained,
                                             int changes)
{
    assert(initialized && name && strcmp(name, "Fake microphone") == 0);
    assert(input == 1 && changes == 0);
    assert(desired->freq == 16000 && desired->format == AUDIO_S16LSB);
    assert(desired->channels == 1 && desired->callback && desired->userdata);
    if (scenario == 6) {
        return 0;
    }
    spec = *desired;
    *obtained = spec;
    status = SDL_AUDIO_PAUSED;
    if (scenario == 7) {
        obtained->freq = 48000;
    }
    return 2;
}

void SDLCALL SDL_PauseAudioDevice(SDL_AudioDeviceID id, int pause)
{
    assert(id == 2 && initialized);
    if (status != SDL_AUDIO_STOPPED) {
        status = pause ? SDL_AUDIO_PAUSED : SDL_AUDIO_PLAYING;
    }
#ifdef DICTATION_WORKER_TEST
    /* Emit on the worker thread when the armed device starts. */
    if (status == SDL_AUDIO_PLAYING) {
        const char *size = getenv("COYOTE_TEST_PCM_BYTES");
        char *end;
        unsigned long count;
        static Uint8 samples[1920000];

        assert(size);
        count = strtoul(size, &end, 10);
        assert(end != size && !*end && count > 0 && count < sizeof samples);
        for (unsigned long i = 0; i < count; ++i) {
            samples[i] = (Uint8)(i % 251);
        }
        spec.callback(spec.userdata, samples, (int)count);
    }
#endif
}

SDL_AudioStatus SDLCALL SDL_GetAudioDeviceStatus(SDL_AudioDeviceID id)
{
    assert(id == 2 && initialized);
    return status;
}

void SDLCALL SDL_LockAudioDevice(SDL_AudioDeviceID id)
{
    assert(id == 2 && initialized && !locked);
    locked = 1;
}

void SDLCALL SDL_UnlockAudioDevice(SDL_AudioDeviceID id)
{
    assert(id == 2 && initialized && locked);
    locked = 0;
}

void SDLCALL SDL_CloseAudioDevice(SDL_AudioDeviceID id)
{
    Uint8 tail[] = {0xff, 0xff};
    assert(id == 2 && initialized && spec.callback && !locked);
    /* Simulate a final callback racing with shutdown. It must not append. */
    spec.callback(spec.userdata, tail, sizeof tail);
    status = SDL_AUDIO_STOPPED;
    ++closed;
    spec = (SDL_AudioSpec){0};
}

Uint32 SDLCALL SDL_GetTicks(void) { return now; }
