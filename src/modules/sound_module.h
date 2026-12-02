#pragma once
#include "value.h"

// The `sound` module: what SOUNDS. Three kinds of object, three mechanics:
//   a live OSCILLATOR, whose frequency can be moved while it sounds;
//   a frozen BUFFER (computed or loaded), which is triggered;
//   a STREAM, whose samples the script produces as they are played (what an emulated sound chip makes).
//
// The rule that governs the whole module: NO Ollin code runs in the audio callback. That callback
// has a deadline of a few milliseconds — missing it is heard as a click — and calling the VM from
// there would mean running bytecode and allocating under that constraint. The waveform is therefore
// computed in C++, with the script only setting numbers, and a formula written in Ollin is sampled
// ONCE, outside the callback.
Value make_sound_module();

// The `Osc` class, one for the whole program: what Osc(...) builds and the handles of sound.osc belong to.
Value osc_class();

// The `Stream` class, the same way: what Stream(rate) builds and the handles of sound.stream belong to.
Value stream_class();

// Reset when a program starts (ollin_run), like ui_reset: the statics survive the VM between two
// playground runs, and an oscillator from the previous program would keep sounding.
void sound_reset();

// Once per frame: opens the output stream as soon as the device is ready — in a browser, only
// after the user's first gesture.
void sound_update();

// The stream API lives in sound_stream_api.cpp: its factory (sound.stream) and the reset of its slots.
struct CallCtx;
int sound_stream_factory(CallCtx& ctx);
void sound_stream_reset();

// What every sound that starts asks of the output: the device (in a browser, only after the user's first gesture), and its stream.
void sound_request_output();
