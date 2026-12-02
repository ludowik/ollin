#pragma once
#include "sound_internal.h"
#include "value.h"
#include <cmath>
#include <stdexcept>
#include <string>

// Argument checks of the `sound` module, and the names of its waveforms. Private to the module: only sound_module.cpp and
// sound_stream_api.cpp include it, the rest of the engine sees sound_module.h.

// The names of the waveforms, in the order of SoundShape (sound_internal.h). `noise` has no frequency but accepts one and ignores it:
// refusing would force the caller to know about that special case.
inline const char* sound_shape_names() {
    return "sine, square, saw, triangle, noise";
}

inline const char* sound_shape_name(int shape) {
    static const char* k_names[] = {"sine", "square", "saw", "triangle", "noise"};
    return (shape >= 0 && shape < SHAPE_COUNT) ? k_names[shape] : k_names[0];
}

inline int sound_shape_index(const std::string& name, const char* fn) {
    for (int i = 0; i < SHAPE_COUNT; i++) {
        if (name == sound_shape_name(i))
            return i;
    }
    throw std::runtime_error(std::string(fn) + ": unknown waveform '" + name + "' — available: " +
                             sound_shape_names());
}

// Validation of what a script passes. A misuse must be reported even without a device: the module is compiled in every build, so the
// integration container, which has none, runs the same checks as a browser.

// Note name to hertz: "A4" is 440, then "C#5", "Eb3", and "C-1" for the lowest octave. Equal
// temperament does the arithmetic, so there is no frequency table to copy.
inline double sound_note_hz(const std::string& name, const char* fn) {
    static const int k_semitones[] = {9, 11, 0, 2, 4, 5, 7};   // A B C D E F G
    if (name.empty())
        throw std::runtime_error(std::string(fn) + ": empty note name");
    char letter = name[0];
    if (letter >= 'a' && letter <= 'g')
        letter = (char)(letter - 'a' + 'A');
    if (letter < 'A' || letter > 'G')
        throw std::runtime_error(std::string(fn) + ": unknown note '" + name + "' — expected A to G, like \"C#4\"");
    int semitone = k_semitones[letter - 'A'];
    size_t k = 1;
    if (k < name.size() && (name[k] == '#' || name[k] == 'b')) {
        semitone += (name[k] == '#') ? 1 : -1;
        k++;
    }
    bool negative = name[k] == '-';
    if (negative)
        k++;
    if (k >= name.size())
        throw std::runtime_error(std::string(fn) + ": note '" + name + "' has no octave — write for example \"A4\"");
    int octave = 0;
    for (; k < name.size(); k++) {
        if (name[k] < '0' || name[k] > '9')
            throw std::runtime_error(std::string(fn) + ": note '" + name + "': unreadable octave");
        octave = octave * 10 + (name[k] - '0');
    }
    if (negative)
        octave = -octave;
    if (octave < -1 || octave > 9)
        throw std::runtime_error(std::string(fn) + ": octave out of [-1;9] in '" + name + "'");
    // MIDI number, then equal temperament around A 440.
    int midi = (octave + 1) * 12 + semitone;
    return 440.0 * std::pow(2.0, (midi - 69) / 12.0);
}

// Usable audible frequency. The upper bound is not arbitrary: past half the sample rate a wave
// folds back and goes down instead of up.
//
// A NOTE NAME is accepted everywhere a frequency is — here and nowhere else: this single gate
// covers sound.osc, sound.tone and osc.freq at once.
inline double sound_check_freq(const Value* args, int argc, int i, const char* fn) {
    if (i >= argc || args[i].is_nil())
        return -1.0;   // missing: the caller keeps its current value
    if (args[i].is_string())
        return sound_note_hz(args[i].as_string(), fn);
    if (!args[i].is_number())
        throw std::runtime_error(std::string(fn) + ": frequency must be a number of hertz or a note name");
    double hz = args[i].as_num();
    if (!(hz >= 0.0 && hz <= 20000.0))   // written so that NaN, which compares false to everything, is refused too
        throw std::runtime_error(std::string(fn) + ": frequency out of [0;20000] hertz");
    return hz;
}

inline int sound_check_shape(const Value* args, int argc, int i, const char* fn) {
    if (i >= argc || args[i].is_nil())
        return SHAPE_SINE;
    if (!args[i].is_string())
        throw std::runtime_error(std::string(fn) + ": waveform must be a name — " + sound_shape_names());
    return sound_shape_index(args[i].as_string(), fn);
}

// Envelope: four numbers, three of them durations in seconds and one a sustain level in [0;1]. A
// negative duration is refused — it is a typo, not an intention.
inline void sound_check_envelope(const Value* args, int argc, const char* fn) {
    if (argc < 4)
        throw std::runtime_error(std::string(fn) + ": expected attack, decay, sustain, release");
    for (int i = 0; i < 4; i++) {
        if (!args[i].is_number())
            throw std::runtime_error(std::string(fn) + ": all four values must be numbers");
        if (!(args[i].as_num() >= 0.0))
            throw std::runtime_error(std::string(fn) + ": no value may be negative");
    }
    if (!(args[2].as_num() <= 1.0))
        throw std::runtime_error(std::string(fn) + ": sustain is a level, between 0 and 1");
}

inline double sound_check_hold(const Value* args, int argc, const char* fn) {
    if (argc < 1 || args[0].is_nil())
        return -1.0;   // a HELD note: it sounds until release()
    if (!args[0].is_number())
        throw std::runtime_error(std::string(fn) + ": duration must be a number of seconds");
    if (!(args[0].as_num() > 0.0))
        throw std::runtime_error(std::string(fn) + ": duration must be > 0");
    return args[0].as_num();
}

// Length of a buffer, in seconds. The upper bound guards against a typo: generating ten seconds
// already takes 441,000 calls into the script's function, and a duration accidentally given in
// milliseconds would freeze the engine.
inline double sound_check_duration(const Value* args, int argc, int i, const char* fn) {
    if (i >= argc || !args[i].is_number())
        throw std::runtime_error(std::string(fn) + ": duration must be a number of seconds");
    double d = args[i].as_num();
    if (!(d > 0.0))
        throw std::runtime_error(std::string(fn) + ": duration must be > 0");
    if (d > k_max_buffer_seconds)
        throw std::runtime_error(std::string(fn) + ": duration exceeds " +
                                 std::to_string((int)k_max_buffer_seconds) + " seconds");
    return d;
}

// The sample rate of a stream, in hertz: what the script's samples are produced at. Below 8 kHz speech is already gone, and above
// 96 kHz nothing a device plays is left to gain.
inline double sound_check_rate(const Value* args, int argc, int i, const char* fn) {
    if (i >= argc || !args[i].is_number())
        throw std::runtime_error(std::string(fn) + ": expected the stream's sample rate, in hertz");
    double r = args[i].as_num();
    if (!(r >= 8000.0 && r <= 96000.0))
        throw std::runtime_error(std::string(fn) + ": sample rate out of [8000;96000] hertz");
    return r;
}

// Volume and pan are clamped silently, like the master volume. A pan of -1 is left, 0 centre and 1 right, following raylib and p5.
// Returns false when the argument is missing (the caller then READS the value); NaN is refused, since it would poison the mix for good.
inline bool sound_unit_arg(const Value* args, int argc, int i, const char* fn, const char* what, double mini, double& out) {
    if (i >= argc || args[i].is_nil())
        return false;
    if (!args[i].is_number())
        throw std::runtime_error(std::string(fn) + ": " + what + " must be a number");
    double v = args[i].as_num();
    if (v != v)
        throw std::runtime_error(std::string(fn) + ": " + what + " must be a number");
    out = v < mini ? mini : (v > 1.0 ? 1.0 : v);
    return true;
}

// A sample the script computed, held to [-1;1]; NaN counts as silence.
inline double sound_clamp_sample(double v) {
    if (v != v)
        return 0.0;
    return v < -1.0 ? -1.0 : (v > 1.0 ? 1.0 : v);
}

// The volume and pan accessors, the same for every kind of sound: with no argument they READ the field, with one they write it and return
// the handle, which makes them chainable.
inline int sound_unit_accessor(CallCtx& ctx, std::atomic<double>& field, const char* fn, const char* what, double mini) {
    double v = 0.0;
    if (!sound_unit_arg(ctx.args + 1, ctx.argc - 1, 0, fn, what, mini, v))
        return ctx.ret(Value(field.load(std::memory_order_relaxed)));
    field.store(v, std::memory_order_relaxed);
    return ctx.ret(ctx.args[0]);
}
