#pragma once
#include <string>
// The keyboard module: keyboard capture for graphical programs.

// Called once per frame from the render loop (graphics_module.cpp):
// pumps the keys and calls keyboard.pressed(key) and the others when they exist. /
// keyboard.released(key) (key = a key name), and keyboard.typed(text) with the text the keys produced.
void keyboard_poll();

// True when keyboard_poll saw at least one press during the current frame. Needed
// because the queue of presses is CONSUMED by keyboard_poll: reading it again would give nothing.
bool keyboard_pressed_any();

// Resets the held-key state. Called at the start of every gfx_run, since s_down is static and
// persists across runs on the shared WASM instance.
void keyboard_reset();

// The keys that something else than the keyboard holds, a controller (gamepad_module.h): the program sees them pressed,
// held and released as the others, several holders counting as one. `name` is a name that keyboard_knows, and each hold
// has its let go. To be called after keyboard_poll. In the builds without a screen no key is ever held.
bool keyboard_knows(const std::string& name);
void keyboard_hold(const std::string& name);
void keyboard_let_go(const std::string& name);

// The keyboard of a phone, which keyboard.show() and keyboard.hide() raise and lower, and which ui text fields use for
// themselves. No-ops outside the browser.
void keyboard_show();
void keyboard_hide();

// Whether the user closed the keyboard of a phone since the last call (its "done" key, a swipe). A ui text field takes it
// for "validate". False outside the browser.
bool keyboard_dismissed();
