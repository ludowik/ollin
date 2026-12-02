#pragma once
#include "sound_internal.h"
#include <cmath>

// The waveforms, ONE table for what is played live (the mixer) and what is sampled in advance (sound.tone), compiled in every build.
//
// Correction of a DISCONTINUITY (PolyBLEP). A sawtooth or a square computed directly jumps from one value to another between two samples, and
// that jump carries harmonics far above half the sample rate, which FOLD back down as inharmonic partials. Hence a metallic, out-of-tune sound,
// all the more noticeable as the pitch glides — the folded partials go down as the note goes up.
//
// The remedy: near the jump, subtract the polynomial that rounds it over the duration of one sample. `t` is the phase, in [0;1), and `dt` its
// advance per sample. With `dt` = 0 the correction is nil and the shape is the plain, naive one.
inline double poly_blep(double t, double dt) {
    if (t < dt) {
        t = t / dt - 1.0;
        return -t * t;
    }
    if (t > 1.0 - dt) {
        t = (t - 1.0) / dt + 1.0;
        return t * t;
    }
    return 0.0;
}

constexpr double k_tau = 6.283185307179586;

inline float wave_sample(int shape, double phase, double dt, Rng& noise) {
    switch (shape) {
    case SHAPE_SQUARE: {   // two discontinuities per turn, at 0 and at 0.5
        double s = phase < 0.5 ? 1.0 : -1.0;
        s += poly_blep(phase, dt);
        double half = phase + 0.5;
        if (half >= 1.0)
            half -= 1.0;
        s -= poly_blep(half, dt);
        return (float)s;
    }
    case SHAPE_SAW:   // a single discontinuity, where 1 wraps to 0
        return (float)(2.0 * phase - 1.0 - poly_blep(phase, dt));
    case SHAPE_TRIANGLE:
        // The triangle is left DIRECT: it has no jump, only two slope breaks, and its harmonics fall off as 1/n² instead of 1/n, so its folding
        // sits more than twenty decibels below that of the two shapes above. Correcting it would take a second polynomial, on the slope, for
        // an inaudible gain.
        return (float)(1.0 - 4.0 * std::fabs(phase - 0.5));
    case SHAPE_NOISE:
        return (float)noise.signed_unit();
    default:  // sine
        return (float)std::sin(phase * k_tau);
    }
}
