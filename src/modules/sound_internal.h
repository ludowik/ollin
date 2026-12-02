#pragma once
#include "../rng.h"
#include "sound_env.h"
#include <atomic>
#include <cstdint>
#include <vector>

// Boundary between the `sound` module's API and its OUTPUT.
//
// The voice state and all the API logic live in sound_module.cpp, which is compiled in EVERY
// build: that is what makes oscillators testable without a device, in the integration container
// that has none. Only the output changes — sound_output.cpp with raylib (a stream and a mixer),
// sound_output_stub.cpp without (nothing at all).
//
// The mixer reads this table from the AUDIO THREAD while the script writes it, so every parameter
// is atomic and the table has a FIXED size: a growing vector would move the voices out from under
// the mixer.

constexpr int k_max_voices = 16;

// Every voice and every tone starts its noise from the same seed: the noise is the same sequence each time.
constexpr uint64_t k_noise_seed = 0x9e3779b9u;

// The exposed names live in string literals (hence camelCase, see sound_check.h); this order is the one the mixer's shape switch relies on.
enum SoundShape { SHAPE_SINE = 0, SHAPE_SQUARE, SHAPE_SAW, SHAPE_TRIANGLE, SHAPE_NOISE, SHAPE_COUNT };

// What the mixer does to a sound's level, whatever the sound is.
// Pan without a dip at the centre: each side stays at full volume until the middle is passed.
inline void pan_gains(float pan, float& left, float& right) {
    left = pan > 0.0f ? 1.0f - pan : 1.0f;
    right = pan < 0.0f ? 1.0f + pan : 1.0f;
}

// Gain ramp, in seconds. Starting or stopping a sound abruptly produces a very audible click, so the gain reaches its target over a
// few milliseconds — too fast to be heard as a fade, slow enough to remove the discontinuity. Below `k_silent_gain` it counts as zero.
constexpr double k_gain_ramp_seconds = 0.005;
constexpr float k_silent_gain = 0.0001f;

// Is a mix actually running? Only then does a released voice keep sounding on its own, and only then is its slot worth protecting: with no
// output (a headless build, or the browser before the first gesture opens the device) nothing ever finishes an envelope, so a slot given
// back by free() would never come back into use.
bool sound_output_running();

// How many blocks the mixer has mixed.
uint64_t sound_mix_epoch();

// A slot given back to its table. `wait` is whether the mixer could have seen it in use: mark_mixed() says it was played or started since it
// was taken, and only taking the slot again (a fresh Retired) forgets it, so giving back twice (free(), then the reset of a program) cannot
// lose it. A slot that was never played cannot be under a block's read, so it is free at once. The stamp is the epoch it was given back at:
// the mixer may have read the slot in the block then under way, and once a whole block has gone by since, it cannot. Without a mixer
// running nothing reads a slot, and the epoch never moves (a browser before its first gesture), so the answer is yes.
struct Retired {
    bool wait = false;
    uint64_t epoch = 0;
    void mark_mixed() {
        wait = true;
    }
    void give_back() {
        epoch = sound_mix_epoch();
    }
    bool clear() const {
        return !wait || !sound_output_running() || sound_mix_epoch() > epoch;
    }
};

struct Voice {
    // Written by the script, read by the audio thread.
    std::atomic<bool> active{false};
    std::atomic<int> shape{0};
    // DOUBLE, not float: a script must read back exactly what it wrote, and 0.01 stored as a
    // float comes back as 0.009999999776, which no longer equals itself. Verified lock-free on
    // both targets (native x86-64 and wasm), as the audio thread requires.
    std::atomic<double> freq{440.0};
    std::atomic<double> volume{0.5};
    std::atomic<double> pan{0.0};
    // The envelope is OPT-IN: without it the volume applies as is, and an oscillator with no
    // envelope behaves exactly as it did before envelopes existed.
    std::atomic<bool> env_used{false};
    std::atomic<double> env_attack{0.01};
    std::atomic<double> env_decay{0.05};
    std::atomic<double> env_sustain{0.7};
    std::atomic<double> env_release{0.2};
    // Back to what a new voice has, for a slot that is taken again: every parameter the script can write, so that a recycled voice does
    // not hand its previous owner's envelope to the next.
    void reset_params() {
        active.store(false, std::memory_order_relaxed);
        shape.store(0, std::memory_order_relaxed);
        freq.store(440.0, std::memory_order_relaxed);
        volume.store(0.5, std::memory_order_relaxed);
        pan.store(0.0, std::memory_order_relaxed);
        env_used.store(false, std::memory_order_relaxed);
        env_attack.store(0.01, std::memory_order_relaxed);
        env_decay.store(0.05, std::memory_order_relaxed);
        env_sustain.store(0.7, std::memory_order_relaxed);
        env_release.store(0.2, std::memory_order_relaxed);
        env_hold.store(-1.0, std::memory_order_relaxed);
        gate.store(false, std::memory_order_relaxed);
    }
    // Time before the automatic release, as passed to trigger(duration); a negative value means
    // the note is held until release().
    std::atomic<double> env_hold{-1.0};
    // A COUNTER, not a flag: re-triggering a note that is still sounding must restart from the
    // attack, which a boolean already set to true could not express.
    std::atomic<uint32_t> trigger_id{0};
    std::atomic<bool> gate{false};
    // Private to the audio thread.
    double phase = 0.0;
    float gain = 0.0f;
    Rng noise{k_noise_seed};  // the voice's own: a shared generator would be shared state on the audio thread
    uint32_t seen_trigger = 0;
    double env_t = 0.0;        // time elapsed since the trigger
    double env_hold_at = -1.0; // moment of release, -1 while the note is held
    // Private to the main thread: the script-side handle identity.
    uint32_t gen = 1;
    bool used = false;
    uint64_t born = 0;   // creation rank, so the OLDEST voice is recycled first
};

Voice* sound_voices();

// Opens the output stream when the device is ready, and does nothing otherwise: a voice started
// too early simply waits — it is already active and will sound as soon as the stream exists.
// Called every frame and when an oscillator starts.
void sound_output_ensure();

// Buffers: a COMPUTED (or loaded) sound, triggered on demand.
// The samples are written once, by the main thread, then only READ by the mixer — and only while
// `playing` is true. That invariant is what makes the memory safe without a lock: reusing a slot
// therefore means silencing it first, then waiting for one mix block to elapse (see mix_epoch
// below), because a block already under way may have read `playing` before we cleared it.

constexpr int k_max_buffers = 32;

// Maximum length of a buffer. Generating one second of audio takes 44,100 calls into the script's
// function, so this bound keeps a typo — a duration in milliseconds taken for seconds — from
// freezing the engine for minutes.
constexpr double k_max_buffer_seconds = 10.0;

struct Buf {
    std::vector<float> samples;   // mono; the pan is applied on playback
    std::atomic<bool> playing{false};
    std::atomic<bool> loop{false};
    std::atomic<double> volume{0.5};
    std::atomic<double> pan{0.0};
    std::atomic<double> rate{1.0};
    // Private to the audio thread.
    double pos = 0.0;
    // Private to the main thread.
    uint32_t gen = 1;
    bool used = false;
    Retired retired;
    // Back to what a new buffer has, for a slot that is taken again.
    void reset_params() {
        playing.store(false, std::memory_order_relaxed);
        loop.store(false, std::memory_order_relaxed);
        volume.store(0.5, std::memory_order_relaxed);
        pan.store(0.0, std::memory_order_relaxed);
        rate.store(1.0, std::memory_order_relaxed);
    }
};

Buf* sound_buffers();

// Streams: samples PRODUCED AS THEY ARE PLAYED, by the script, one frame's worth at a time — what an emulated sound chip makes.
// A single-producer, single-consumer ring: the main thread writes samples and then publishes `head`; the audio thread reads them
// and publishes `tail`. Neither takes a lock, and neither ever touches what the other owns: the main thread never moves `tail`
// (a clear is a REQUEST the mixer carries out, unless the slot is idle or nothing mixes: then nobody can be reading), and the mixer never writes the ring. The mixer resamples from the stream's own rate
// to the device's (see stream_mix), and plays nothing until `prebuffer` samples are queued, so a frame that comes late costs one gap
// and not a stutter on every following block.

constexpr int k_max_streams = 4;
constexpr uint32_t k_stream_capacity = 1u << 15;   // samples; a power of two, so a position is an index by a mask

struct PcmStream {
    // Written by the script, read by the audio thread.
    std::atomic<bool> active{false};
    std::atomic<double> volume{0.5};
    std::atomic<double> pan{0.0};
    std::atomic<uint32_t> head{0};          // samples ever written; the main thread's
    std::atomic<uint32_t> tail{0};          // samples ever read; the audio thread's
    std::atomic<uint32_t> flush_id{0};      // a clear is asked by moving this ...
    std::atomic<uint32_t> flush_to{0};      // ... and the position it asks to drop everything before
    std::atomic<uint32_t> underruns{0};     // times the mixer found the queue empty while playing
    std::atomic<bool> idle{true};           // set by the mixer once the stream is stopped AND has faded to silence: only then may the slot be reused
    std::atomic<uint32_t> seen_flush{0};    // the last clear the mixer carried out; the script reads it to tell a clear is pending
    float ring[k_stream_capacity];
    double rate = 44100.0;                  // the stream's sample rate; set while the slot is idle, read once it is active
    // Private to the audio thread.
    float gain = 0.0f;
    float prev = 0.0f;                      // the two samples the output is interpolated between
    float cur = 0.0f;
    double frac = 0.0;                      // how far from `prev` towards `cur`
    bool buffering = true;                  // waiting for the queue to fill
    bool starving = false;                  // the queue ran dry: the output is gliding to zero over one step before it waits
    // Private to the main thread.
    uint32_t gen = 1;
    bool used = false;
    Retired retired;
    // Back to what a new stream has, for a slot that is taken again (the mixer's own state is `rest` in sound_stream.cpp).
    void reset_params(double stream_rate) {
        active.store(false, std::memory_order_relaxed);
        volume.store(0.5, std::memory_order_relaxed);
        pan.store(0.0, std::memory_order_relaxed);
        head.store(0, std::memory_order_relaxed);
        tail.store(0, std::memory_order_relaxed);
        flush_id.store(0, std::memory_order_relaxed);
        flush_to.store(0, std::memory_order_relaxed);
        seen_flush.store(0, std::memory_order_relaxed);
        underruns.store(0, std::memory_order_relaxed);
        rate = stream_rate;
    }
};

PcmStream* sound_streams();

// The stream API lives in sound_stream_api.cpp: its factory (sound.stream) and the reset of its slots.
struct CallCtx;
int sound_stream_factory(CallCtx& ctx);
void sound_stream_reset();

// What every sound that starts asks of the output: the device (in a browser, only after the user's first gesture), and its stream.
void sound_request_output();

// Mixes `frames` stereo frames of the stream into `out` (interleaved, ADDED to what is there), at the device's sample rate.
// Compiled in every build, so the ring and the resampling are testable without a device (tests/unit/sound_stream_test.cpp).
void stream_mix(PcmStream& s, float* out, unsigned int frames, double device_rate);

// The queue's length, as the script sees it: a pending clear counts as empty.
uint32_t stream_queued(const PcmStream& s);

// GLOBAL pause: the mixer returns silence and advances neither the phases nor the read positions.
// That is what sets it apart from a zero volume, where everything would keep running and resuming
// would find the sound further along than where it was left.
bool sound_paused();
void sound_set_paused(bool paused);


