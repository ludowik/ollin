#pragma once
// The letters. The fonts are built into the engine, hence the same picture everywhere, and known by their number. A size is
// in logical units, and the space between the letters follows it: a measure and the drawing it is for cannot disagree.
#include "platform/geometry.h"

int font_count();
const char* font_name(int font);
// -1 for an unknown name.
int font_index(const char* name);
int font_default();

// False while the window is closed: no font is loaded then, and the functions below need one.
bool font_usable(int font);
// From the top of a line down to its BASELINE, the line the letters sit on.
float font_ascent(int font, float size);
Vec2 text_size(int font, const char* text, float size);
// `at` is the top left corner.
void draw_text(int font, const char* text, Vec2 at, float size, Rgba color);
