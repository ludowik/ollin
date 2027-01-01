#pragma once
// The sound output of the machine: one stereo stream, which the engine fills. The layers of src/platform say what the
// engine asks of the machine, in its own terms; src/platform/raylib answers with raylib, src/platform/none with nothing.

// Writes `frames` pairs of samples (left, right), from -1 to 1. Called on the audio thread, under a deadline of a few
// milliseconds: no allocation, no lock, no Ollin code.
using AudioFill = void (*)(float* samples, unsigned int frames);

// A machine with no sound card answers false, and stays silent.
bool audio_out_open();
bool audio_out_is_open();

// Starts asking `fill` for the sound. Once, after audio_out_open.
void audio_out_start(AudioFill fill, int sample_rate);

// The level of everything, from 0 to 1.
void audio_out_set_volume(float volume);

// From now on, every gesture of the user wakes a sound that the system suspended. Before the first gesture: the browser
// lets a sound start from one, and from nothing else.
void audio_out_wake_on_gesture();
