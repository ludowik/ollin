#include "platform/input.h"
#include <raylib.h>
#ifdef __EMSCRIPTEN__
#include <emscripten.h>
#endif

struct KeyRun {
    Key first;
    int code;   // raylib's
    int count;
};

static const KeyRun KEYS[] = {
    {Key::A, KEY_A, 26},
    {Key::ZERO, KEY_ZERO, 10},
    {Key::F1, KEY_F1, 12},
    {Key::SPACE, KEY_SPACE, 1},
    {Key::ENTER, KEY_ENTER, 1},
    {Key::KEYPAD_ENTER, KEY_KP_ENTER, 1},
    {Key::ESCAPE, KEY_ESCAPE, 1},
    {Key::BACKSPACE, KEY_BACKSPACE, 1},
    {Key::TAB, KEY_TAB, 1},
    {Key::DEL, KEY_DELETE, 1},
    {Key::LEFT, KEY_LEFT, 1},
    {Key::RIGHT, KEY_RIGHT, 1},
    {Key::UP, KEY_UP, 1},
    {Key::DOWN, KEY_DOWN, 1},
    {Key::LEFT_SHIFT, KEY_LEFT_SHIFT, 1},
    {Key::RIGHT_SHIFT, KEY_RIGHT_SHIFT, 1},
    {Key::LEFT_CTRL, KEY_LEFT_CONTROL, 1},
    {Key::RIGHT_CTRL, KEY_RIGHT_CONTROL, 1},
    {Key::LEFT_ALT, KEY_LEFT_ALT, 1},
    {Key::RIGHT_ALT, KEY_RIGHT_ALT, 1},
};

bool input_key_down(Key key) {
    for (const KeyRun& run : KEYS) {
        int rank = (int)key - (int)run.first;
        if (rank >= 0 && rank < run.count)
            return IsKeyDown(run.code + rank);
    }
    return false;
}

Key input_next_key() {
    int code = GetKeyPressed();
    if (code == 0)
        return Key::NONE;
    for (const KeyRun& run : KEYS) {
        int rank = code - run.code;
        if (rank >= 0 && rank < run.count)
            return (Key)((int)run.first + rank);
    }
    return Key::OTHER;
}

uint32_t input_next_char() {
    return (uint32_t)GetCharPressed();
}

static_assert((int)Button::LEFT == MOUSE_BUTTON_LEFT && (int)Button::RIGHT == MOUSE_BUTTON_RIGHT &&
              (int)Button::MIDDLE == MOUSE_BUTTON_MIDDLE);

Vec2 input_mouse() {
    return {(float)GetMouseX(), (float)GetMouseY()};
}

Vec2 input_mouse_move() {
    const Vector2 d = GetMouseDelta();
    return {d.x, d.y};
}

Vec2 input_mouse_wheel() {
    const Vector2 w = GetMouseWheelMoveV();
    return {w.x, w.y};
}

bool input_mouse_down(Button button) {
    return IsMouseButtonDown((int)button);
}

bool input_mouse_pressed(Button button) {
    return IsMouseButtonPressed((int)button);
}

// raylib's list of fingers LIES in two cases, and it cannot be handed over as is:
//
// 1. Two fingers lifted in the SAME event. emscripten passes the UNION of the fingers still down
//    (e.touches) and those that have just lifted (e.changedTouches), and raylib, which removes only
//    one per event — it leaves its loop at the first — keeps the other in its list until the next
//    touch event, sometimes forever. This case is covered by CONSTRUCTION (the lifted identifier is
//    remembered) and NOT by measurement: the test harness, with its synthetic events, does not
//    reproduce it.
// 2. Focus loss (tab switched, application left): the browser sends NO touchend at all, so every
//    finger stays "down" indefinitely. IsWindowFocused() is not enough — MEASURED: with only that
//    focus test, a held note kept sounding after a blur, and it answers false on a real phone as soon as
//    a browser ornament takes over, which cut off fingers that were still down.
//
// In both cases the script would see a phantom contact, and a note held by that contact would never
// stop. So we listen to the browser — but ONLY to remove.
//
// DIRECTION OF THE FILTER, never to be inverted: the browser is proof of a LIFT, never permission to
// press. Taking its list of pressed fingers as the truth and accepting only what it contains was
// tried, and lost contacts that were still pressed on a real phone: everything that list ignores — a
// missed event, an identifier renumbered by the graphics layer, a focus wrongly reported for as long
// as an address bar is up — became a cancellation. A doubt must leave the finger alive; only a
// touchend, a touchcancel or a focus loss kills it. The absence of regression is MEASURED: a contact
// the browser no longer mentions in any list stays alive.

#ifdef __EMSCRIPTEN__
// Listening in CAPTURE on window: nothing is intercepted from raylib, which keeps its own listeners
// and its mouse emulation. Two sets, with clearly distinct roles:
//   __ollinTouchHeld — a mirror of e.touches, whose ONLY purpose is to feed the second one on blur;
//   __ollinTouchGone — the identifiers whose lift we have SEEN, the only set the filter reads.
// An identifier leaves Gone as soon as a finger presses again with that number: the browser recycles
// them, and without this the next finger would be born already dead.
static void install_dom_watch() {
    static bool installed = false;
    if (installed)
        return;
    installed = true;
    EM_ASM({
        window.__ollinTouchGone = new Set();
        window.__ollinTouchHeld = new Set();
        var held = function(e) {
            var s = new Set();
            for (var i = 0; i < e.touches.length; i++) {
                s.add(e.touches[i].identifier);
                window.__ollinTouchGone.delete(e.touches[i].identifier);
            }
            window.__ollinTouchHeld = s;
        };
        var lifted = function(e) {
            for (var i = 0; i < e.changedTouches.length; i++)
                window.__ollinTouchGone.add(e.changedTouches[i].identifier);
            held(e);
        };
        // No array or object literal here: EM_ASM is a MACRO, and a comma outside parentheses
        // separates its arguments, at which point the block no longer compiles.
        var opt = { capture: true };
        opt.passive = true;
        var bind = function(names, fn) {
            var list = names.split(' ');
            for (var i = 0; i < list.length; i++)
                window.addEventListener(list[i], fn, opt);
        };
        bind('touchstart touchmove', held);
        bind('touchend touchcancel', lifted);
        // Focus loss: no touchend arrives, so we declare lifted every finger we knew was down. That
        // is the only reason __ollinTouchHeld exists.
        var dropAll = function() {
            window.__ollinTouchHeld.forEach(function(id) { window.__ollinTouchGone.add(id); });
            window.__ollinTouchHeld = new Set();
        };
        window.addEventListener('blur', dropAll);
        document.addEventListener('visibilitychange', function() {
            if (document.hidden)
                dropAll();
        });
    });
}

// ONE crossing of the JavaScript boundary per frame: we pass the identifiers raylib reports and get
// back, as a bit mask, those whose lift has been seen. Querying the set contact by contact cost one
// round trip per finger.
//
// The same pass FORGETS the lifted identifiers raylib no longer reports: there is then no phantom
// left to filter, and without that forgetting the set would grow for the whole session, since the
// browser does not necessarily recycle its identifiers.
static int lifted_mask(const int* ids, int n) {
    return EM_ASM_INT({
        var gone = window.__ollinTouchGone;
        if (!gone)
            return 0;
        var mask = 0;
        var seen = new Set();
        for (var i = 0; i < $1; i++) {
            var id = HEAP32[($0 >> 2) + i];
            seen.add(id);
            if (gone.has(id))
                mask |= 1 << i;
        }
        gone.forEach(function(id) {
            if (!seen.has(id))
                gone.delete(id);
        });
        return mask;
    }, ids, n);
}

static void forget_all_lifted() {
    EM_ASM({
        if (window.__ollinTouchGone)
            window.__ollinTouchGone.clear();
    });
}
#else
static void install_dom_watch() {
}

// Outside the browser raylib's list is the only source, and simultaneous lifts do not arise: the
// desktop reports no touch contacts at all.
static int lifted_mask(const int*, int) {
    return 0;
}

static void forget_all_lifted() {
}
#endif

int input_fingers(Finger* out) {
    static bool had_some = false;
    install_dom_watch();
    int raw = GetTouchPointCount();
    if (raw > k_max_fingers)
        raw = k_max_fingers;
    // No contact reported means no phantom is possible, so there is nothing to filter and the set of
    // lifted identifiers is of no further use. We cross the boundary only at the TRANSITION, since
    // otherwise a frame without a single finger — nearly all of a program — would pay a round trip to
    // receive an empty mask.
    if (raw == 0) {
        if (had_some)
            forget_all_lifted();
        had_some = false;
        return 0;
    }
    had_some = true;
    int ids[k_max_fingers];
    for (int i = 0; i < raw; i++)
        ids[i] = GetTouchPointId(i);
    const int lifted = lifted_mask(ids, raw);
    int count = 0;
    for (int i = 0; i < raw; i++) {
        if (lifted & (1 << i))
            continue;
        const Vector2 p = GetTouchPosition(i);
        out[count++] = {ids[i], {p.x, p.y}};
    }
    return count;
}

#ifdef __EMSCRIPTEN__
// The browser is asked and not raylib, which forgets a controller that was connected before the program started, and
// has no pressure for the triggers.
void input_pads(Pad* out) {
    constexpr int k_numbers = 7; // for each: the buttons, the two axes of each stick, the two triggers
    float numbers[k_max_pads * k_numbers];
    const int there = EM_ASM_INT(
        {
            var pads = null;
            try {
                pads = navigator.getGamepads ? navigator.getGamepads() : null;
            } catch (e) {
                // A page shown inside another one may not be allowed to ask.
            }
            if (!pads)
                return 0;
            var mask = 0;
            for (var i = 0; i < $1 && i < pads.length; i++) {
                var pad = pads[i];
                if (!pad || !pad.connected)
                    continue;
                mask |= 1 << i;
                var at = ($0 >> 2) + i * $2;
                var down = 0;
                for (var b = 0; b < pad.buttons.length && b < $3; b++) {
                    if (pad.buttons[b].pressed)
                        down |= 1 << b;
                }
                HEAPF32[at] = down;
                for (var a = 0; a < 4; a++)
                    HEAPF32[at + 1 + a] = pad.axes[a] || 0;
                HEAPF32[at + 5] = pad.buttons[6] ? pad.buttons[6].value : 0;
                HEAPF32[at + 6] = pad.buttons[7] ? pad.buttons[7].value : 0;
            }
            return mask;
        },
        numbers, k_max_pads, k_numbers, (int)PadButton::COUNT);
    for (int i = 0; i < k_max_pads; i++) {
        out[i] = Pad{};
        if (!(there & (1 << i)))
            continue;
        const float* n = numbers + i * k_numbers;
        out[i] = Pad{true, (uint32_t)n[0], {n[1], n[2]}, {n[3], n[4]}, n[5], n[6]};
    }
}

std::string input_pad_name(int place) {
    char* text = (char*)EM_ASM_INT(
        {
            var pads = navigator.getGamepads ? navigator.getGamepads() : null;
            var pad = pads ? pads[$0] : null;
            var bytes = new TextEncoder().encode(pad ? pad.id : '');
            var ptr = _malloc(bytes.length + 1);
            if (!ptr)
                return 0;
            HEAPU8.set(bytes, ptr);
            HEAPU8[ptr + bytes.length] = 0;
            return ptr;
        },
        place);
    std::string name = text ? text : "";
    free(text);
    return name;
}
#else
// By PadButton.
static const int PAD_BUTTONS[] = {
    GAMEPAD_BUTTON_RIGHT_FACE_DOWN, GAMEPAD_BUTTON_RIGHT_FACE_RIGHT, GAMEPAD_BUTTON_RIGHT_FACE_LEFT,
    GAMEPAD_BUTTON_RIGHT_FACE_UP,   GAMEPAD_BUTTON_LEFT_TRIGGER_1,   GAMEPAD_BUTTON_RIGHT_TRIGGER_1,
    GAMEPAD_BUTTON_LEFT_TRIGGER_2,  GAMEPAD_BUTTON_RIGHT_TRIGGER_2,  GAMEPAD_BUTTON_MIDDLE_LEFT,
    GAMEPAD_BUTTON_MIDDLE_RIGHT,    GAMEPAD_BUTTON_LEFT_THUMB,       GAMEPAD_BUTTON_RIGHT_THUMB,
    GAMEPAD_BUTTON_LEFT_FACE_UP,    GAMEPAD_BUTTON_LEFT_FACE_DOWN,   GAMEPAD_BUTTON_LEFT_FACE_LEFT,
    GAMEPAD_BUTTON_LEFT_FACE_RIGHT,
};
static_assert(sizeof(PAD_BUTTONS) / sizeof(PAD_BUTTONS[0]) == (size_t)PadButton::COUNT);

void input_pads(Pad* out) {
    for (int i = 0; i < k_max_pads; i++) {
        out[i] = Pad{};
        if (!IsGamepadAvailable(i))
            continue;
        out[i].there = true;
        for (int b = 0; b < (int)PadButton::COUNT; b++) {
            if (IsGamepadButtonDown(i, PAD_BUTTONS[b]))
                out[i].buttons |= 1u << b;
        }
        auto axis = [i](int code) { return GetGamepadAxisMovement(i, code); };
        out[i].left = {axis(GAMEPAD_AXIS_LEFT_X), axis(GAMEPAD_AXIS_LEFT_Y)};
        out[i].right = {axis(GAMEPAD_AXIS_RIGHT_X), axis(GAMEPAD_AXIS_RIGHT_Y)};
        out[i].l2 = (axis(GAMEPAD_AXIS_LEFT_TRIGGER) + 1.0f) / 2.0f; // -1 at rest
        out[i].r2 = (axis(GAMEPAD_AXIS_RIGHT_TRIGGER) + 1.0f) / 2.0f;
    }
}

std::string input_pad_name(int place) {
    return IsGamepadAvailable(place) ? GetGamepadName(place) : "";
}
#endif
