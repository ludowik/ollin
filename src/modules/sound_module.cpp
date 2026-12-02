#include "sound_module.h"
#include "audio_module.h"
#include "module_utils.h"
#include "sound_check.h"
#include "sound_internal.h"
#include "sound_wave.h"
#include <atomic>
#include <cmath>
#include <string>
#include <vector>

// The `sound` module: its API and state, in EVERY build. The output, by contrast, depends on
// raylib (sound_output.cpp / sound_output_stub.cpp) — see sound_internal.h.
//
// An oscillator is a VOICE in a fixed table. The script only ever handles a {slot, gen} handle and
// never a pointer: `gen` detects a stale handle instead of silently addressing whichever voice
// recycled the slot.

namespace {

Value make_handle(int slot) {
    return make_slot_handle(osc_class(), slot, sound_voices()[slot].gen);
}

int handle_slot(const Value& self, const char* fn) {
    uint32_t gen;
    int i = read_slot_handle(self, osc_class(), fn, "an oscillator", gen);
    if (i < 0 || i >= k_max_voices || sound_voices()[i].gen != gen)
        throw std::runtime_error(std::string(fn) + ": this oscillator no longer exists");
    return i;
}

// A free slot, otherwise the OLDEST STOPPED voice. Without this recycling a program creating
// oscillators on demand would exhaust the table, and a voice that is still sounding is never
// stolen.
//
// The creation rank decides, rather than the first slot that comes: "the first stopped one" kept
// hammering voice 0 and never touched the others, so one oscillator could survive twenty creations
// while its neighbour did not survive a single one (observed).
uint64_t s_born_counter = 0;

// A voice only sounds if something renders it. Without an output, an envelope is never finished,
// so a slot given back by free() would stay protected for ever and the sixteenth creation would
// fail with "no oscillator available" (measured with the headless binary).
bool voice_sounding(const Voice& v) {
    if (!sound_output_running())
        return false;
    return v.active.load(std::memory_order_relaxed) || v.gain > 0.0f;
}

int alloc_voice() {
    Voice* v = sound_voices();
    for (int i = 0; i < k_max_voices; i++) {
        // Returned by `free` but not yet silent: the slot is free, the SOUND is not. Taking it back
        // would cut off the note tail the script has just released.
        if (!v[i].used && !voice_sounding(v[i]))
            return i;
    }
    int chosen = -1;
    for (int i = 0; i < k_max_voices; i++) {
        if (voice_sounding(v[i]))
            continue;
        if (chosen < 0 || v[i].born < v[chosen].born)
            chosen = i;
    }
    if (chosen >= 0) {
        v[chosen].gen++;
        return chosen;
    }
    throw std::runtime_error("sound: no oscillator available (" + std::to_string(k_max_voices) +
                             " at a time, all still sounding)");
}

int make_osc(const Value* args, int argc, const char* fn, int shape_forced) {
    double hz = sound_check_freq(args, argc, 0, fn);
    int shape = shape_forced >= 0 ? shape_forced : sound_check_shape(args, argc, 1, fn);
    int slot = alloc_voice();
    Voice& v = sound_voices()[slot];
    v.used = true;
    v.born = ++s_born_counter;
    v.reset_params();
    v.shape.store(shape, std::memory_order_relaxed);
    if (hz >= 0.0)
        v.freq.store(hz, std::memory_order_relaxed);
    v.gain = 0.0f;
    v.phase = 0.0;
    return slot;
}

// The conversion is exposed as such: a script building a scale needs the number, not only an
// oscillator.
int sound_note(CallCtx& ctx) {
    if (ctx.argc < 1 || !ctx.args[0].is_string())
        throw std::runtime_error("sound.note: expected a note name, like \"C#4\"");
    return ctx.ret(Value(sound_note_hz(ctx.args[0].as_string(), "sound.note")));
}

int sound_osc(CallCtx& ctx) {
    return ctx.ret(make_handle(make_osc(ctx.args, ctx.argc, "sound.osc", -1)));
}

// Osc([freq [, shape]]): the constructor, the same as sound.osc.
int osc_init(CallCtx& ctx) {
    adopt_slot_handle(ctx.args[0], make_handle(make_osc(ctx.args + 1, ctx.argc - 1, "Osc", -1)));
    return ctx.ret(Value{});
}

// Per-waveform shortcuts, as in p5: more readable than a name passed as a string, and a misspelled
// name becomes impossible.
template <int SHAPE>
int sound_shape_factory(CallCtx& ctx) {
    static const char* k_fn[] = {"sound.sine", "sound.square", "sound.saw", "sound.triangle", "sound.noise"};
    return ctx.ret(make_handle(make_osc(ctx.args, ctx.argc, k_fn[SHAPE], SHAPE)));
}

int method_start(CallCtx& ctx) {
    int i = handle_slot(ctx.args[0], "sound.start");
    sound_request_output();   // starting a sound implicitly asks for the device
    sound_voices()[i].active.store(true, std::memory_order_relaxed);
    return ctx.ret(ctx.args[0]);
}

int method_stop(CallCtx& ctx) {
    int i = handle_slot(ctx.args[0], "sound.stop");
    sound_voices()[i].active.store(false, std::memory_order_relaxed);
    return ctx.ret(ctx.args[0]);
}

int method_is_playing(CallCtx& ctx) {
    int i = handle_slot(ctx.args[0], "sound.isPlaying");
    return ctx.ret(Value::make_bool(sound_voices()[i].active.load(std::memory_order_relaxed)));
}

// The accessors follow the gfx.font rule: with no argument they READ, with one they write and
// return the handle, which makes them chainable.
int method_freq(CallCtx& ctx) {
    int i = handle_slot(ctx.args[0], "sound.freq");
    double hz = sound_check_freq(ctx.args + 1, ctx.argc - 1, 0, "sound.freq");
    if (hz < 0.0)
        return ctx.ret(Value(sound_voices()[i].freq.load(std::memory_order_relaxed)));
    sound_voices()[i].freq.store(hz, std::memory_order_relaxed);
    return ctx.ret(ctx.args[0]);
}

int method_volume(CallCtx& ctx) {
    int i = handle_slot(ctx.args[0], "sound.volume");
    return sound_unit_accessor(ctx, sound_voices()[i].volume, "sound.volume", "volume", 0.0);
}

int method_pan(CallCtx& ctx) {
    int i = handle_slot(ctx.args[0], "sound.pan");
    return sound_unit_accessor(ctx, sound_voices()[i].pan, "sound.pan", "pan", -1.0);
}

int method_shape(CallCtx& ctx) {
    int i = handle_slot(ctx.args[0], "sound.shape");
    if (ctx.argc < 2 || ctx.args[1].is_nil())
        return ctx.ret(Value(std::string(sound_shape_name(sound_voices()[i].shape.load(std::memory_order_relaxed)))));
    sound_voices()[i].shape.store(sound_check_shape(ctx.args + 1, ctx.argc - 1, 0, "sound.shape"),
                            std::memory_order_relaxed);
    return ctx.ret(ctx.args[0]);
}

// The envelope belongs to the oscillator rather than to a separate object as in p5: there it can
// modulate any Web Audio parameter, here it has a single target — a voice's volume. A second kind of
// handle would therefore add nothing worth remembering.
int method_envelope(CallCtx& ctx) {
    int i = handle_slot(ctx.args[0], "sound.envelope");
    Voice& v = sound_voices()[i];
    if (ctx.argc < 2) {
        Value m = Value::make_map();
        m.map_set(Value(std::string("attack")), Value(v.env_attack.load(std::memory_order_relaxed)));
        m.map_set(Value(std::string("decay")), Value(v.env_decay.load(std::memory_order_relaxed)));
        m.map_set(Value(std::string("sustain")), Value(v.env_sustain.load(std::memory_order_relaxed)));
        m.map_set(Value(std::string("release")), Value(v.env_release.load(std::memory_order_relaxed)));
        return ctx.ret(m);
    }
    sound_check_envelope(ctx.args + 1, ctx.argc - 1, "sound.envelope");
    v.env_attack.store(ctx.args[1].as_num(), std::memory_order_relaxed);
    v.env_decay.store(ctx.args[2].as_num(), std::memory_order_relaxed);
    v.env_sustain.store(ctx.args[3].as_num(), std::memory_order_relaxed);
    v.env_release.store(ctx.args[4].as_num(), std::memory_order_relaxed);
    v.env_used.store(true, std::memory_order_relaxed);
    return ctx.ret(ctx.args[0]);
}

// trigger([duration]) plays the note. Without a duration it is HELD until release(); with one, the
// release starts by itself at the deadline, which is enough for a beep or a melody note.
int method_trigger(CallCtx& ctx) {
    int i = handle_slot(ctx.args[0], "sound.trigger");
    double hold = sound_check_hold(ctx.args + 1, ctx.argc - 1, "sound.trigger");
    Voice& v = sound_voices()[i];
    v.env_used.store(true, std::memory_order_relaxed);
    v.env_hold.store(hold, std::memory_order_relaxed);
    v.gate.store(true, std::memory_order_relaxed);
    // The counter is incremented LAST: it is what the mixer watches to restart from the attack, and
    // it must find the other parameters already set.
    v.trigger_id.fetch_add(1, std::memory_order_relaxed);
    sound_request_output();
    v.active.store(true, std::memory_order_relaxed);
    return ctx.ret(ctx.args[0]);
}

int method_release(CallCtx& ctx) {
    int i = handle_slot(ctx.args[0], "sound.release");
    sound_voices()[i].gate.store(false, std::memory_order_relaxed);
    return ctx.ret(ctx.args[0]);
}

// free() means "I no longer need this". Without it a script could NOT create its oscillators on
// demand: alloc_voice takes back the oldest stopped voice, so any handle still held risked
// addressing a recycled slot — the error is reported, but the program is broken. Hence the
// pre-allocated pool every polyphonic script had to write.
//
// The note is NOT cut: the envelope is released as `release` would, and the slot is only handed back
// once silent — alloc_voice already refuses a voice whose gain has not fallen. Cutting abruptly
// would click, and would lose the note tail the script has just released.
int method_free(CallCtx& ctx) {
    int i = handle_slot(ctx.args[0], "sound.free");
    Voice& v = sound_voices()[i];
    v.gate.store(false, std::memory_order_relaxed);
    if (!v.env_used.load(std::memory_order_relaxed))
        v.active.store(false, std::memory_order_relaxed);   // with no envelope, nothing to fade out
    v.used = false;
    v.gen++;   // the handle goes stale: reusing it is reported, not silently ignored
    return ctx.ret(Value{});
}


// Buffers: a COMPUTED sound, triggered on demand.
// Same pattern as the voices: a fixed table and a {slot, gen} handle. What differs is the lifetime
// of the SAMPLES, which the mixer reads from another thread — hence the reuse protocol described in
// sound_internal.h.

Value buffer_class();

Value make_buffer_handle(int slot) {
    return make_slot_handle(buffer_class(), slot, sound_buffers()[slot].gen);
}

int buffer_slot(const Value& self, const char* fn) {
    uint32_t gen;
    int i = read_slot_handle(self, buffer_class(), fn, "a sound", gen);
    if (i < 0 || i >= k_max_buffers || sound_buffers()[i].gen != gen)
        throw std::runtime_error(std::string(fn) + ": this sound no longer exists");
    return i;
}

// A free slot, otherwise the one returned longest ago — provided a mix block has gone by since it was given back. Without that wait, a
// block already under way could read the samples while they are replaced; a slot never played cannot be under a block's read, so it needs
// no wait (Retired, sound_internal.h).
int alloc_buffer() {
    Buf* b = sound_buffers();
    int chosen = -1;
    for (int i = 0; i < k_max_buffers; i++) {
        if (b[i].used && b[i].playing.load(std::memory_order_relaxed))
            continue;   // a sound that is playing is never taken
        if (!b[i].retired.clear())
            continue;
        if (chosen < 0 || (!b[i].used && b[chosen].used) || (b[i].used == b[chosen].used && b[i].retired.epoch < b[chosen].retired.epoch))
            chosen = i;
    }
    if (chosen < 0)
        throw std::runtime_error("sound: no sound slot available (" + std::to_string(k_max_buffers) +
                                 " at a time)");
    b[chosen].gen++;
    return chosen;
}

int new_buffer(std::vector<float>&& samples) {
    int slot = alloc_buffer();
    Buf& b = sound_buffers()[slot];
    b.used = true;
    b.played = false;
    b.retired = Retired();
    b.samples = std::move(samples);
    b.playing.store(false, std::memory_order_relaxed);
    b.loop.store(false, std::memory_order_relaxed);
    b.volume.store(0.5, std::memory_order_relaxed);
    b.pan.store(0.0, std::memory_order_relaxed);
    b.rate.store(1.0, std::memory_order_relaxed);
    b.pos = 0.0;
    return slot;
}

// A sound given back: silenced now, its slot free again once a block has gone by (see alloc_buffer).
void retire_buffer(Buf& b) {
    b.playing.store(false, std::memory_order_relaxed);
    b.retired.give_back(b.played);
}

// A tone is the SAME waveform table as the oscillator's (sound_wave.h), sampled here once and for all, so a buffer costs nothing to play.
// With no phase step the table is the plain shape, without the band-limiting correction a moving pitch needs.
int sound_tone(CallCtx& ctx) {
    const char* FN = "sound.tone";
    double hz = sound_check_freq(ctx.args, ctx.argc, 0, FN);
    if (hz < 0.0)
        throw std::runtime_error(std::string(FN) + ": expected a frequency as first argument");
    double duration = sound_check_duration(ctx.args, ctx.argc, 1, FN);
    int shape = sound_check_shape(ctx.args, ctx.argc, 2, FN);
    size_t n = (size_t)(duration * k_audio_sample_rate);
    std::vector<float> samples(n);
    double phase = 0.0;
    double step = hz / (double)k_audio_sample_rate;
    Rng noise(k_noise_seed);
    for (size_t i = 0; i < n; i++) {
        samples[i] = wave_sample(shape, phase, 0.0, noise);
        phase += step;
        if (phase >= 1.0)
            phase -= 1.0;
    }
    return ctx.ret(make_buffer_handle(new_buffer(std::move(samples))));
}

// The script's formula is sampled ONCE, here, on the main thread: it never enters the audio
// callback, where running bytecode under a hard deadline would be heard as a crackle.
int sound_generate(CallCtx& ctx) {
    const char* FN = "sound.generate";
    double duration = sound_check_duration(ctx.args, ctx.argc, 0, FN);
    if (ctx.argc < 2 || !ctx.args[1].is_callable())
        throw std::runtime_error(std::string(FN) + ": expected a second argument: a function of time");
    Value f = ctx.args[1];
    size_t n = (size_t)(duration * k_audio_sample_rate);
    std::vector<float> samples(n);
    VM* vm = VM::current();
    double period = 1.0 / (double)k_audio_sample_rate;
    for (size_t i = 0; i < n; i++) {
        Value r = vm->call_value(f, Value((double)i * period));
        // A non-numeric value counts as zero: throwing on the 30,000th sample would give an
        // incomprehensible message, and the formula is usually right everywhere else.
        double v = r.is_number() ? r.as_num() : 0.0;
        samples[i] = (float)sound_clamp_sample(v);
    }
    return ctx.ret(make_buffer_handle(new_buffer(std::move(samples))));
}

int buf_play(CallCtx& ctx) {
    int i = buffer_slot(ctx.args[0], "sound.play");
    sound_request_output();
    Buf& b = sound_buffers()[i];
    b.pos = 0.0;   // replaying starts from the beginning, as PlaySound does
    b.played = true;
    b.playing.store(true, std::memory_order_relaxed);
    return ctx.ret(ctx.args[0]);
}

int buf_stop(CallCtx& ctx) {
    int i = buffer_slot(ctx.args[0], "sound.stop");
    retire_buffer(sound_buffers()[i]);
    return ctx.ret(ctx.args[0]);
}

int buf_is_playing(CallCtx& ctx) {
    int i = buffer_slot(ctx.args[0], "sound.isPlaying");
    return ctx.ret(Value::make_bool(sound_buffers()[i].playing.load(std::memory_order_relaxed)));
}

int buf_volume(CallCtx& ctx) {
    int i = buffer_slot(ctx.args[0], "sound.volume");
    return sound_unit_accessor(ctx, sound_buffers()[i].volume, "sound.volume", "volume", 0.0);
}

int buf_pan(CallCtx& ctx) {
    int i = buffer_slot(ctx.args[0], "sound.pan");
    return sound_unit_accessor(ctx, sound_buffers()[i].pan, "sound.pan", "pan", -1.0);
}

// `rate` changes the playback speed, hence both the pitch AND the length, like speeding up a
// record. It is p5's name, and it makes clear this is not a transposition.
int buf_rate(CallCtx& ctx) {
    int i = buffer_slot(ctx.args[0], "sound.rate");
    if (ctx.argc < 2 || ctx.args[1].is_nil())
        return ctx.ret(Value(sound_buffers()[i].rate.load(std::memory_order_relaxed)));
    if (!ctx.args[1].is_number())
        throw std::runtime_error("sound.rate: rate must be a number");
    double r = ctx.args[1].as_num();
    if (!(r > 0.0 && r <= 16.0))
        throw std::runtime_error("sound.rate: rate out of ]0;16]");
    sound_buffers()[i].rate.store(r, std::memory_order_relaxed);
    return ctx.ret(ctx.args[0]);
}

int buf_loop(CallCtx& ctx) {
    int i = buffer_slot(ctx.args[0], "sound.loop");
    if (ctx.argc < 2 || ctx.args[1].is_nil()) {
        sound_buffers()[i].loop.store(true, std::memory_order_relaxed);
        return ctx.ret(ctx.args[0]);
    }
    if (!ctx.args[1].is_bool())
        throw std::runtime_error("sound.loop: expected true, false, or no argument");
    sound_buffers()[i].loop.store(ctx.args[1].as_bool(), std::memory_order_relaxed);
    return ctx.ret(ctx.args[0]);
}

// Accessors: what makes synthesis VERIFIABLE.
// Without them the only thing a test could check would be the refusals: the integration container
// has no sound card, and nobody is listening.

int buf_duration(CallCtx& ctx) {
    int i = buffer_slot(ctx.args[0], "sound.duration");
    return ctx.ret(Value((double)sound_buffers()[i].samples.size() / (double)k_audio_sample_rate));
}

int buf_peak(CallCtx& ctx) {
    int i = buffer_slot(ctx.args[0], "sound.peak");
    double peak = 0.0;
    for (float s : sound_buffers()[i].samples) {
        double a = s < 0.0f ? -(double)s : (double)s;
        if (a > peak)
            peak = a;
    }
    return ctx.ret(Value(peak));
}

// Sample at time t, in seconds. Outside the buffer it returns zero, like the surrounding silence,
// rather than an error: a test sweeping over time readily overshoots the end by a few
// microseconds.
int buf_sample(CallCtx& ctx) {
    int i = buffer_slot(ctx.args[0], "sound.sample");
    if (ctx.argc < 2 || !ctx.args[1].is_number())
        throw std::runtime_error("sound.sample: expected a time in seconds");
    double t = ctx.args[1].as_num();
    const std::vector<float>& d = sound_buffers()[i].samples;
    if (t < 0.0)
        return ctx.ret(Value(0.0));
    size_t idx = (size_t)(t * k_audio_sample_rate);
    if (idx >= d.size())
        return ctx.ret(Value(0.0));
    return ctx.ret(Value((double)d[idx]));
}

// The envelope is applied TO THE SAMPLES, once: a buffer has no held note, so the release ends
// exactly at the end of the sound. It is the same function the mixer uses (sound_env.h), so a test
// on a buffer validates the curve for both.
int buf_envelope(CallCtx& ctx) {
    int i = buffer_slot(ctx.args[0], "sound.envelope");
    sound_check_envelope(ctx.args + 1, ctx.argc - 1, "sound.envelope");
    Adsr e;
    e.attack = ctx.args[1].as_num();
    e.decay = ctx.args[2].as_num();
    e.sustain = ctx.args[3].as_num();
    e.release = ctx.args[4].as_num();
    std::vector<float>& d = sound_buffers()[i].samples;
    double duration = (double)d.size() / (double)k_audio_sample_rate;
    double hold = duration - e.release;
    if (hold < 0.0)
        hold = 0.0;
    for (size_t k = 0; k < d.size(); k++) {
        double t = (double)k / (double)k_audio_sample_rate;
        d[k] = (float)((double)d[k] * adsr_level(e, t, hold));
    }
    return ctx.ret(ctx.args[0]);
}

Value make_buffer_class() {
    return MapBuilder(Value::make_class("Sound"))
        .fn("play", buf_play)
        .fn("stop", buf_stop)
        .fn("isPlaying", buf_is_playing)
        .fn("volume", buf_volume)
        .fn("pan", buf_pan)
        .fn("rate", buf_rate)
        .fn("loop", buf_loop)
        .fn("duration", buf_duration)
        .fn("peak", buf_peak)
        .fn("sample", buf_sample)
        .fn("envelope", buf_envelope)
        .done();
}

Value buffer_class() {
    static Value cls = make_buffer_class();
    return cls;
}

Value make_osc_class() {
    return MapBuilder(Value::make_class("Osc"))
        .fn("init", osc_init)
        .fn("start", method_start)
        .fn("stop", method_stop)
        .fn("isPlaying", method_is_playing)
        .fn("freq", method_freq)
        .fn("volume", method_volume)
        .fn("pan", method_pan)
        .fn("shape", method_shape)
        .fn("envelope", method_envelope)
        .fn("trigger", method_trigger)
        .fn("release", method_release)
        .fn("free", method_free)
        .done();
}

} // namespace

Value osc_class() {
    static Value cls = make_osc_class();
    return cls;
}

// The voice table lives HERE, in the file compiled everywhere: the output reaches it only through
// sound_voices(), so the mixer needs to know nothing about the module.
Voice* sound_voices() {
    static Voice table[k_max_voices];
    return table;
}

// Pause flag: read by the mixer on every block, written by the session (the audio module).
std::atomic<bool>& paused_flag() {
    static std::atomic<bool> paused{false};
    return paused;
}

bool sound_paused() {
    return paused_flag().load(std::memory_order_relaxed);
}

void sound_set_paused(bool paused) {
    paused_flag().store(paused, std::memory_order_relaxed);
}

Buf* sound_buffers() {
    static Buf table[k_max_buffers];
    return table;
}

void sound_reset() {
    sound_set_paused(false);
    // The buffers are SILENCED but their samples are not freed: a mix block already under way may
    // still read them, and there is no hurry — the slot will be reused later, once a block has
    // elapsed (see alloc_buffer).
    Buf* b = sound_buffers();
    for (int i = 0; i < k_max_buffers; i++) {
        retire_buffer(b[i]);
        b[i].used = false;
        b[i].gen++;
        b[i].played = false;
    }
    sound_stream_reset();
    Voice* v = sound_voices();
    for (int i = 0; i < k_max_voices; i++) {
        v[i].active.store(false, std::memory_order_relaxed);
        v[i].used = false;
        v[i].gen++;
    }
}

void sound_update() {
    sound_output_ensure();
}

// Starting any sound implicitly asks for the device: in a browser it opens only after the user's first gesture, and a call that forgets the
// first half never wakes it.
void sound_request_output() {
    audio_wake();
    sound_output_ensure();
}

Value make_sound_module() {
    return MapBuilder()
        .fn("osc", sound_osc)
        .fn("stream", sound_stream_factory)
        .set("sine", Value::make_builtin(sound_shape_factory<SHAPE_SINE>))
        .set("square", Value::make_builtin(sound_shape_factory<SHAPE_SQUARE>))
        .set("saw", Value::make_builtin(sound_shape_factory<SHAPE_SAW>))
        .set("triangle", Value::make_builtin(sound_shape_factory<SHAPE_TRIANGLE>))
        .set("noise", Value::make_builtin(sound_shape_factory<SHAPE_NOISE>))
        .fn("note", sound_note)
        .fn("tone", sound_tone)
        .fn("generate", sound_generate)
        .done();
}
