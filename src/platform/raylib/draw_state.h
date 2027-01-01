#pragma once
// Between the files that draw with raylib. Its shapes wait in one batch, drawn when something it cannot hold comes.

void batch_ready();   // before raylib adds a shape: the place asked by draw_placed is in force
void batch_flush();   // everything that waits is drawn now

// The letters of a distance-field font are read by a shader, and switching shader empties the batch: so it stays BOUND after
// a text, and a run of texts and plain shapes is one draw call. Shapes go through a white texel, which the shader leaves as
// it is. Whatever draws a texture with soft edges ends the run first, or they would be cut at one half.
void text_run_end();

void port_back();   // the whole of the surface being drawn into, after a drawing elsewhere
void text_release();
void solids_release();
