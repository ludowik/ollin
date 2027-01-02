#pragma once
#include "value.h"

// The `gamepad` module: the game controllers, and the keys that they hold.
//
//   gamepad.list()               the controllers that are connected, {id, name}; `id` goes from 1 to 4 and stays the
//   same gamepad.isDown(button, id)   whether a button is down gamepad.stick(side, id)      x, y of the "left" stick or
//   of the "right" one, each from -1 to 1, y going down the screen gamepad.trigger(side, id)    how far the "left" or
//   "right" trigger is pulled, from 0 to 1 gamepad.pressed = func(button, id)    gamepad.released = func(button, id)
//   gamepad.keys                 button name -> the key it holds for the `keyboard` module
//
// Without an `id`, a reading is about all the controllers: a game for one player need not know which one is held.
//
// A program written for a keyboard is played with a controller as it is: gamepad.keys gives the arrows to the cross,
// and to the left stick with it, and a few keys to the buttons. A program changes an entry, or empties the map when it
// reads the controller itself and does not want the keys as well.
//
// A browser shows a controller to a page only once one of its buttons was pressed there: the press that reveals it is
// told like any other.
Value make_gamepad_module();

// Samples the controllers once for the frame. To be called before the input callbacks, keyboard_poll included.
void gamepad_begin_frame();

// Compares the sample with what was told: holds and lets go of the keys, calls pressed and released. To be called after
// keyboard_poll, which forgets the presses of the frame before.
void gamepad_poll();

// Whether gamepad_poll told a press in this frame.
bool gamepad_pressed_any();

// When a program starts. What is held then is not told: the button that started it is not its own.
void gamepad_reset();
