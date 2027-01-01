#include "touch_module.h"
#include "graphics_internal.h"
#include "module_utils.h"
#include "value.h"
#include "vm.h"
#include "platform/input.h"
#include <cmath>
#include <string>

// Multitouch.
//
// All the work is a DIFF: the input layer gives the fingers that are down and nothing else. We therefore keep the previous
// frame's list and compare, which yields the three events the script expects.

namespace {

struct Point {
    int id = -1;
    float x = 0.0f;      // in the space the script draws in, viewport included
    float y = 0.0f;
    // The SCREEN position, kept beside it: a threshold expressed in real pixels — the pinch's
    // minimum distance — must not become a fraction of a pixel because a game chose a small
    // virtual field. Same rule as the mouse's double-click test.
    float raw_x = 0.0f;
    float raw_y = 0.0f;
};

Point s_prev[k_max_fingers];
int s_prev_count = 0;

int index_of(const Point* list, int n, int id) {
    for (int i = 0; i < n; i++) {
        if (list[i].id == id)
            return i;
    }
    return -1;
}

// Filtered sample of the current frame, taken ONCE by touch_begin_frame: the state count and points
// read is exactly the one the callbacks saw.
Point s_cur[k_max_fingers];
int s_cur_count = 0;

void sample_contacts() {
    Finger fingers[k_max_fingers];
    s_cur_count = input_fingers(fingers, k_max_fingers);
    for (int i = 0; i < s_cur_count; i++) {
        Vec2 at = fingers[i].at;
        s_cur[i].raw_x = at.x;
        s_cur[i].raw_y = at.y;
        gfx_view_map(&at.x, &at.y);   // a contact arrives in the space the script draws in
        s_cur[i].id = fingers[i].id;
        s_cur[i].x = at.x;
        s_cur[i].y = at.y;
    }
}

// The PINCH, derived from two contacts. It lives in the engine and not in every script, because a
// pinch is not simply "two fingers moving": the pair has to be identified, the reference distance
// re-armed whenever that pair changes, and the degenerate case of two fingers on the same point
// kept out of a division. Written once here, the gesture behaves the same in every example.
//
// The gesture's identity is the SORTED pair of identifiers, not the order they come in: the
// input layer may swap its two entries between frames, which would otherwise re-arm the
// reference on every frame and yield a scale of 1 for ever.
int s_pinch_a = -1, s_pinch_b = -1;
float s_pinch_dist = 0.0f;

// Below one pixel the ratio explodes: two fingers pressed at the same point would give a scale of
// several hundred at the first move. Such a gesture is dropped and re-armed on the next frame.
constexpr float k_pinch_min_dist = 1.0f;

void pinch_disarm() {
    s_pinch_a = s_pinch_b = -1;
    s_pinch_dist = 0.0f;
}

// Called once per frame, after the per-finger callbacks: a script that follows its fingers has
// already updated its own state when the zoom arrives.
void pinch_poll(VM* vm, const Value& cb) {
    if (s_cur_count != 2) {
        pinch_disarm();
        return;
    }
    int a = s_cur[0].id, b = s_cur[1].id;
    if (a > b) {
        int t = a;
        a = b;
        b = t;
    }
    // Measured on SCREEN: the reference distance and the minimum below which the ratio explodes are
    // both in real pixels, and a ratio of two screen distances is what the script wants anyway.
    float dx = s_cur[1].raw_x - s_cur[0].raw_x;
    float dy = s_cur[1].raw_y - s_cur[0].raw_y;
    float dist = std::sqrt(dx * dx + dy * dy);
    if (dist < k_pinch_min_dist) {
        pinch_disarm();
        return;
    }
    // A new pair: the reference is armed WITHOUT a callback. Reporting a scale here would compare
    // the distance of two fingers with that of two others — a jump in the middle of the gesture,
    // seen as soon as one finger of a pinch is replaced by another.
    if (a != s_pinch_a || b != s_pinch_b) {
        s_pinch_a = a;
        s_pinch_b = b;
        s_pinch_dist = dist;
        return;
    }
    if (dist == s_pinch_dist)
        return;   // fingers held still: nothing has changed, so the script is not woken
    float scale = dist / s_pinch_dist;
    s_pinch_dist = dist;
    if (!cb.is_callable())
        return;
    Value args[3] = {Value((double)scale), Value((double)((s_cur[0].x + s_cur[1].x) * 0.5f)),
                     Value((double)((s_cur[0].y + s_cur[1].y) * 0.5f))};
    vm->call_value(cb, args, 3);
}

Value callback(const Value& m, const char* nom) {
    return m.map_get(Value(std::string(nom)));
}

int touch_count(CallCtx& ctx) {
    return ctx.ret(Value((int64_t)s_cur_count));
}

// The current contacts, as an array of {id, x, y}: enough to draw visual feedback or drive a
// two-finger control without going through the callbacks.
int touch_points(CallCtx& ctx) {
    // The keys are interned once: a script reading points() every frame to draw feedback would
    // otherwise build three strings per contact per call.
    static const Value K_ID(std::string("id")), K_X(std::string("x")), K_Y(std::string("y"));
    Value arr = Value::make_array();
    for (int i = 0; i < s_cur_count; i++) {
        Value m = Value::make_map();
        m.map_set(K_ID, Value((int64_t)s_cur[i].id));
        m.map_set(K_X, Value((double)s_cur[i].x));
        m.map_set(K_Y, Value((double)s_cur[i].y));
        arr.array_push(m);
    }
    return ctx.ret(arr);
}

} // namespace

// Sampling is a frame step IN ITS OWN RIGHT, not the beginning of touch_poll: the `mouse` callbacks
// run BEFORE, and many of them query touch.count() to know whether the gesture comes from a finger
// (the system emulates the mouse for a single finger). Sampling inside touch_poll left that reading
// one frame behind — a finger already down was seen as "no contact", and the mouse emulation claimed
// the gesture. Observed: the bow in sound_demo no longer followed the finger.
void touch_begin_frame() {
    sample_contacts();
}

bool touch_any() {
    return s_cur_count > 0;
}

void touch_poll() {
    VM* vm = VM::current();
    Value m = vm->get_global("touch");
    if (!m.is_map())
        return;
    Value pressed = callback(m, "pressed");
    Value moved = callback(m, "moved");
    Value released = callback(m, "released");
    Value pinch = callback(m, "pinch");

    // Presses and moves: an identifier absent from the previous frame is a new finger. Three
    // arguments go through the generic form of call_value, since the VM has no three-argument
    // overload and adding one for a single caller would not be justified.
    for (int i = 0; i < s_cur_count; i++) {
        int j = index_of(s_prev, s_prev_count, s_cur[i].id);
        Value args[3] = {Value((int64_t)s_cur[i].id), Value((double)s_cur[i].x), Value((double)s_cur[i].y)};
        if (j < 0) {
            if (pressed.is_callable())
                vm->call_value(pressed, args, 3);
        } else if (moved.is_callable() && (s_cur[i].x != s_prev[j].x || s_cur[i].y != s_prev[j].y)) {
            vm->call_value(moved, args, 3);
        }
    }

    // Lifts: an identifier from the previous frame that has vanished. We report its LAST known
    // position, the one at lift-off no longer being readable.
    for (int i = 0; i < s_prev_count; i++) {
        if (index_of(s_cur, s_cur_count, s_prev[i].id) >= 0)
            continue;
        if (released.is_callable()) {
            Value args[3] = {Value((int64_t)s_prev[i].id), Value((double)s_prev[i].x),
                             Value((double)s_prev[i].y)};
            vm->call_value(released, args, 3);
        }
    }

    pinch_poll(vm, pinch);

    // The current list becomes the next frame's reference. It is copied AFTER the calls, so that if
    // a script callback throws, the state stays consistent.
    for (int i = 0; i < s_cur_count; i++)
        s_prev[i] = s_cur[i];
    s_prev_count = s_cur_count;
}

void touch_reset() {
    s_prev_count = 0;
    s_cur_count = 0;
    pinch_disarm();
}

// The module is an empty map: the script assigns pressed, moved, released and pinch to it, and reads
// count and points. Same pattern as `mouse`.
Value make_touch_module() {
    return MapBuilder()
        .fn("count", touch_count)
        .fn("points", touch_points)
        .done();
}
