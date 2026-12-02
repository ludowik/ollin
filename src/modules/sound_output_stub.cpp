#include "sound_internal.h"
#include <cstdint>

// Sound output, build WITHOUT raylib: there is no device, so nothing to open and nothing to mix.
// All the rest of the `sound` module works — voices exist, their parameters can be read and
// written, validation refuses the same calls. That is what
// makes oscillators testable in a container with no sound card.

void sound_output_ensure() {
}

bool sound_output_running() {
    return false;
}

// With no output nobody reads a slot (Retired::clear): the epoch stands still.
uint64_t sound_mix_epoch() {
    return 0;
}
