#include "platform/input.h"

void input_pads(Pad* out) {
    for (int i = 0; i < k_max_pads; i++)
        out[i] = Pad{};
}

std::string input_pad_name(int) {
    return "";
}
