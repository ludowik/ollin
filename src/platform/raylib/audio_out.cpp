#include "platform/audio_out.h"
#include <raylib.h>
#ifdef __EMSCRIPTEN__
#include <emscripten.h>
#endif

static AudioStream s_stream{};
static AudioFill s_fill = nullptr;

bool audio_out_open() {
    InitAudioDevice();
    return IsAudioDeviceReady();
}

bool audio_out_is_open() {
    return IsAudioDeviceReady();
}

void audio_out_set_volume(float volume) {
    SetMasterVolume(volume);
}

static void fill_stream(void* buffer, unsigned int frames) {
    s_fill((float*)buffer, frames);
}

void audio_out_start(AudioFill fill, int sample_rate) {
    s_fill = fill;
    // About 23 ms at 44.1 kHz: short enough for the sound to follow the click, long enough to
    // survive a heavy frame. In a browser the mixing shares the VM's thread — the backend goes
    // through a ScriptProcessorNode — so a smaller buffer would crackle on the first heavy
    // computation.
    SetAudioStreamBufferSizeDefault(1024);
    s_stream = LoadAudioStream(sample_rate, 32, 2);
    // Compensates raylib's pan law, which is NOT unity at the centre: its mixer applies
    // volume * 0.5 * c * (3 - c²) per channel, that is 0.6875 for a centred stream (c = 0.5).
    // Without this correction a volume asked at 1 came out at 0.687 — measured in the browser with
    // an analyser on the output, then found again in raudio.c.
    SetAudioStreamVolume(s_stream, 1.0f / 0.6875f);
    SetAudioStreamCallback(s_stream, fill_stream);
    PlayAudioStream(s_stream);
}

#ifdef __EMSCRIPTEN__
// A SUSPENDED audio context can only be resumed from the gesture handler itself. That is Safari's
// rule on iOS, and it dooms the engine's own wake-up: audio_wake starts from the render loop, hence outside the
// gesture's call stack, and its resume is refused — for good. The sound was then dead until the tab
// was closed (MEASURED: with the context suspended by force, three further gestures brought no
// sound back).
//
// Safari suspends of its own accord on an interruption (an incoming call, coming back from the
// background, locking), and a context created before any gesture is born suspended. Hence a DOM
// listener, installed ONCE and kept: every gesture retries the resume, which covers both cases
// without the engine having to know which one occurred.
void audio_out_wake_on_gesture() {
    static bool installed = false;
    if (installed)
        return;
    installed = true;
    EM_ASM({
        if (window.__ollinAudioResume)
            return;
        window.__ollinAudioResume = 1;
        var resume = function() {
            var ma = window.miniaudio;
            if (!ma || !ma.devices)
                return;
            for (var i = 0; i < ma.devices.length; i++) {
                var d = ma.devices[i];
                if (d && d.webaudio && d.webaudio.state !== 'running' && d.webaudio.resume)
                    d.webaudio.resume();
            }
        };
        // No array or object literal here: EM_ASM is a MACRO, and a comma outside parentheses
        // separates its arguments.
        var opt = { capture: true };
        opt.passive = true;
        var names = 'pointerdown touchstart touchend mousedown keydown'.split(' ');
        for (var i = 0; i < names.length; i++)
            document.addEventListener(names[i], resume, opt);
    });
}
#else
void audio_out_wake_on_gesture() {
}
#endif
