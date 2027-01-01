#pragma once
// The window of the program, or its canvas in the page, with the clock and the loop that drive it. Sizes are in logical
// units; the screen may hold several pixels in one (window_pixels).
#include <string>

// Opens the window, or gives the one already open a new size and a new title. What was on the graphics card for the one
// before must be freed first: nothing tells whether its context stays.
void window_open(int width, int height, const std::string& title);
bool window_is_open();
void window_resize(int width, int height);
void window_close();

struct PixelSize {
    int width;
    int height;
};
PixelSize window_pixels();

// Between the two, the drawing goes to the screen, in logical units. The second one shows it and reads the input of the
// next frame.
void window_begin_frame();
void window_end_frame();

// Runs `frame` over and over, as fast as the screen shows it. On a computer this returns true once the user closes the
// window or window_stop was called; in a page it returns false at once, and the frames come later.
bool window_run(void (*frame)());
void window_stop();
// The user asked to close it, by its button or the escape key. A page has nothing of the kind.
bool window_closing();

// Whether it was left and came back since the last call: the program may not have run meanwhile.
bool window_came_back();
bool window_is_minimized();   // false in a page, which says it otherwise (gfx_program_hidden)

// How many times in a second the loop is made to run, 0 when nobody knows: a page follows a screen it says nothing of.
int window_frame_rate();

// Seconds since the engine started.
double window_time();
