#pragma once
// What the user does with the machine: keys, pointer, fingers. Read once a frame; positions are in the units of the
// window (window.h), from its top left corner.
#include "platform/geometry.h"
#include <cstdint>

// The letters, the digits and F1 to F12 follow one another.
enum class Key {
    NONE, OTHER,
    A, Z = A + 25, ZERO, NINE = ZERO + 9, F1, F12 = F1 + 11,
    SPACE, ENTER, KEYPAD_ENTER, ESCAPE, BACKSPACE, TAB, DEL, LEFT, RIGHT, UP, DOWN,
    LEFT_SHIFT, RIGHT_SHIFT, LEFT_CTRL, RIGHT_CTRL, LEFT_ALT, RIGHT_ALT,
    COUNT
};

bool input_key_down(Key key);

// The keys pressed since the last frame, one at a time in the order of the presses, then NONE. OTHER is a key that Ollin
// does not name.
Key input_next_key();

// The characters that the keyboard layout and the system made of them, as codepoints, then 0. Some systems include the
// control characters that return or backspace make.
uint32_t input_next_char();

enum class Button { LEFT, RIGHT, MIDDLE };

Vec2 input_mouse();
Vec2 input_mouse_move();   // since the last frame
Vec2 input_mouse_wheel();
bool input_mouse_down(Button button);
bool input_mouse_pressed(Button button);   // went down since the last frame

struct Finger {
    int id;   // the same for as long as the finger stays down; 0 is one like any other
    Vec2 at;
};

// The fingers on the screen, into `out` which has room for k_max_fingers, and how many they are. A finger that was lifted is never among them.
constexpr int k_max_fingers = 8;
int input_fingers(Finger* out);
