#include "keyboard_module.h"
#include "module_utils.h"
#include "ui_module.h"
#include "utf8.h"
#include "value.h"
#include "vm.h"
#include <algorithm>
#include <cctype>
#include <iterator>
#include "platform/input.h"
#include <string>
#ifdef __EMSCRIPTEN__
#include <emscripten.h>
#endif

// The GLFW keyboard is GLOBAL to the window: in the playground, typing or navigating in the
// editor would also feed the running graphical program. The page sets
// window.__ollinKbdBlocked = true when the EDITOR has focus, and we then ignore input on the game
// side. Outside the web there is no editor, so nothing is ever blocked.
//
// The flag is cached by keyboard_poll, once per frame: querying the DOM through EM_ASM on every
// isDown would be costly on a hot path.
static bool s_blocked = false;

static bool query_blocked() {
#ifdef __EMSCRIPTEN__
    return EM_ASM_INT({ return window.__ollinKbdBlocked ? 1 : 0; }) != 0;
#else
    return false;
#endif
}

// Functions are assigned to the `keyboard` module and the engine calls whichever exist, with no
// activation needed:
//   keyboard.pressed = func(key) ... end   key pressed (an event)
//   keyboard.released = func(key) ... end   key released (an event)
//   keyboard.typed = func(text) ... end       text typed (an event): what the keys PRODUCE, which a key name cannot say
//   keyboard.show() / keyboard.hide()         the keyboard of a phone, which a canvas cannot raise by itself
// plus a HELD-state builtin, for continuous movement:
//   keyboard.isDown(key) -> whether the key is down right now.
// `key` is a key NAME: "a".."z", "0".."9", "space", "return", "escape", "backspace", "tab",
// "left"/"right"/"up"/"down", "shift"/"ctrl"/"alt", "f1".."f12", and so on.
// `text` is the characters the keyboard layout and the system made of the presses of the frame, in UTF-8: an accent,
// a hyphen, an apostrophe, a capital, a dead key's result. A fast typist or a paste gives several characters in one
// call. Control characters (return, tab, backspace) are never part of it: they are key names, for keyboard.pressed.
// While a ui text field is edited it takes the text and the control keys instead (ui_editing, ui_module.h), and neither
// typed nor keyboard.pressed is called.
// On a phone the text comes from an invisible element of the page that holds the focus (docs/lib/pg-text-input.js): the
// reasons, and what a browser accepts, are written there. On a computer it comes from the input layer's queue.
//
// Detection happens in keyboard_poll(), called once per frame by the render loop
// (graphics_module.cpp), so the keyboard only works during a gfx.run(...) — or through the
// automatically called draw function.

struct KeyName {
    Key key;
    const char* name;
};

static const KeyName KEY_NAMES[] = {
    {Key::SPACE, "space"},         {Key::ENTER, "return"},        {Key::KEYPAD_ENTER, "return"},
    {Key::ESCAPE, "escape"},       {Key::BACKSPACE, "backspace"}, {Key::TAB, "tab"},
    {Key::DEL, "delete"},          {Key::LEFT, "left"},           {Key::RIGHT, "right"},
    {Key::UP, "up"},               {Key::DOWN, "down"},
    {Key::LEFT_SHIFT, "shift"},    {Key::RIGHT_SHIFT, "shift"},   {Key::LEFT_CTRL, "ctrl"},
    {Key::RIGHT_CTRL, "ctrl"},     {Key::LEFT_ALT, "alt"},        {Key::RIGHT_ALT, "alt"},
};

// "" for a key that has no name, which is ignored.
static std::string key_name(Key key) {
    if (key >= Key::A && key <= Key::Z)
        return std::string(1, (char)('a' + ((int)key - (int)Key::A)));
    if (key >= Key::ZERO && key <= Key::NINE)
        return std::string(1, (char)('0' + ((int)key - (int)Key::ZERO)));
    if (key >= Key::F1 && key <= Key::F12)
        return "f" + std::to_string((int)key - (int)Key::F1 + 1);
    for (const KeyName& k : KEY_NAMES) {
        if (k.key == key)
            return k.name;
    }
    return "";
}

// The keys whose press reached the program this frame. A keyboard may send the press and the release together (the one of a
// phone does), and the key is then up again before any frame could see it down: it counts as down for the frame of its press.
static bool s_pressed_now[(int)Key::COUNT];

// How many buttons of a controller hold each key. They are not those of the keyboard: a controller does not write in
// the editor, and the program goes on seeing it while the editor has the focus.
static int s_holders[(int)Key::COUNT];

static bool key_down(Key key) {
    return s_holders[(int)key] > 0 || (!s_blocked && (input_key_down(key) || s_pressed_now[(int)key]));
}

// keyboard.isDown(key): is the key down right now? shift, ctrl and alt test both sides of the
// keyboard, and return the one of the keypad too.
static int kbd_is_down(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (ui_editing())
        return ctx.ret(Value::make_bool(false)); // the keys are for the ui text field
    if (argc < 1 || !args[0].is_string())
        return ctx.ret(Value::make_bool(false));
    std::string name = args[0].as_string();
    for (char& c : name)
        c = (char)std::tolower((unsigned char)c);
    bool down = false;
    if (name.size() == 1 && name[0] >= 'a' && name[0] <= 'z') {
        down = key_down((Key)((int)Key::A + name[0] - 'a'));
    } else if (name.size() == 1 && name[0] >= '0' && name[0] <= '9') {
        down = key_down((Key)((int)Key::ZERO + name[0] - '0'));
    } else {
        if (name == "enter")
            name = "return";
        for (const KeyName& k : KEY_NAMES)
            down = down || (name == k.name && key_down(k.key));
        for (int k = (int)Key::F1; k <= (int)Key::F12; k++)
            down = down || (name == key_name((Key)k) && key_down((Key)k));
    }
    return ctx.ret(Value::make_bool(down));
}

// Keys currently held, so that keyboard.released can be emitted. Zero-initialized by static lifetime.
static bool s_down[(int)Key::COUNT];
// Was any key pressed during THIS frame? The input layer's queue is drained right here, so another module
// cannot read it again and asks for this flag instead — sound opens on the user's first gesture,
// see audio_wake.
static bool s_pressed_any = false;

// The text the frame's character queue holds, in UTF-8, without the control characters that some systems put there.
static std::string take_typed() {
    std::string text;
    uint32_t codepoint;
    while ((codepoint = input_next_char()) != 0) {
        if (codepoint < 32 || codepoint == 127)
            continue;
        utf8_encode(codepoint, text);
    }
    return text;
}

// What the page's invisible text element handed over this frame. `active` is false when the element is not the source of
// text (no phone, no tap yet, or a build outside the browser): the engine then reads the input layer's queue.
struct HostText {
    bool active = false;
    std::string text;
};

// Also tells the page whether the program wants text at all (it declared keyboard.typed), since that is what makes the
// page take the focus when the canvas is touched.
static HostText host_text(bool wanted) {
    HostText host;
#ifdef __EMSCRIPTEN__
    int len = -1;
    char* p = (char*)EM_ASM_INT(
        {
            var t = window.__ollinTextInput;
            if (!t) {
                HEAP32[$1 >> 2] = -1;
                return 0;
            }
            var s = t.frame($0 != 0);
            if (s === null) {
                HEAP32[$1 >> 2] = -1;
                return 0;
            }
            if (s === '') {
                HEAP32[$1 >> 2] = 0;
                return 0;
            }
            var bytes = new TextEncoder().encode(s);
            var ptr = _malloc(bytes.length + 1);
            if (!ptr) {
                HEAP32[$1 >> 2] = 0;
                return 0;
            }
            HEAPU8.set(bytes, ptr);
            HEAPU8[ptr + bytes.length] = 0;
            HEAP32[$1 >> 2] = bytes.length;
            return ptr;
        },
        wanted ? 1 : 0, &len);
    host.active = len >= 0;
    if (p) {
        host.text.assign(p, (size_t)len);
        free(p);
    }
#else
    (void)wanted;
#endif
    return host;
}

void keyboard_show() {
#ifdef __EMSCRIPTEN__
    EM_ASM({
        var t = window.__ollinTextInput;
        if (t)
            t.show();
    });
#endif
}

void keyboard_hide() {
#ifdef __EMSCRIPTEN__
    EM_ASM({
        var t = window.__ollinTextInput;
        if (t)
            t.hide();
    });
#endif
}

bool keyboard_dismissed() {
#ifdef __EMSCRIPTEN__
    return EM_ASM_INT({
        var t = window.__ollinTextInput;
        return t && t.takeDismissed() ? 1 : 0;
    }) != 0;
#else
    return false;
#endif
}

// keyboard.trace([lines]): the last lines of what the page saw of the phone's keyboard, newest last — the focus it took
// and lost, the keys it sent, the size of the visible area. A diagnostic for a device out of reach; "" outside the browser.
static int kbd_trace(CallCtx& ctx) {
    int count = 12;
    if (ctx.argc > 0 && ctx.args[0].is_number())
        count = (int)ctx.args[0].as_num();
    std::string text;
#ifdef __EMSCRIPTEN__
    char* p = (char*)EM_ASM_INT(
        {
            var t = window.__ollinTextInput;
            var s = t ? t.trace($0) : '';
            var bytes = new TextEncoder().encode(s);
            var ptr = _malloc(bytes.length + 1);
            if (!ptr)
                return 0;
            HEAPU8.set(bytes, ptr);
            HEAPU8[ptr + bytes.length] = 0;
            return ptr;
        },
        count);
    if (p) {
        text = p;
        free(p);
    }
#else
    (void)count;
#endif
    return ctx.ret(Value(text));
}

// keyboard.covered(): the share, from 0 to 1, of the bottom of the drawing area that the keyboard of a phone hides. The page holds
// the area at the size it had before the keyboard came (pg-text-input.js), so the keyboard covers its bottom; a program that wants
// its picture or its field to stay in view fits itself into the rest. The bar of shortcuts of a tablet that has a
// hardware keyboard counts too. 0 when nothing covers the area, and outside the browser.
static int kbd_covered(CallCtx& ctx) {
    double share = 0.0;
#ifdef __EMSCRIPTEN__
    share = EM_ASM_DOUBLE({
        var t = window.__ollinTextInput;
        return t ? t.covered() : 0;
    });
#endif
    return ctx.ret(Value(share));
}

// keyboard.isUp(): whether the keyboard of a phone or a tablet is on the screen. The bar of shortcuts, which covered() counts, is not
// one: the page tells them apart by their height. Always false outside the browser.
static int kbd_is_up(CallCtx& ctx) {
    bool up = false;
#ifdef __EMSCRIPTEN__
    up = EM_ASM_INT({
        var t = window.__ollinTextInput;
        return t && t.isUp() ? 1 : 0;
    });
#endif
    return ctx.ret(Value::make_bool(up));
}

static int kbd_show(CallCtx& ctx) {
    keyboard_show();
    return ctx.ret(Value());
}

static int kbd_hide(CallCtx& ctx) {
    keyboard_hide();
    return ctx.ret(Value());
}

// Clears the held state. Called at the start of every gfx_run: on the shared WASM instance
// s_down is static and would otherwise survive from one run to the next, so a key held across a
// reset would produce a keyboard.released with no keyboard.pressed.
void keyboard_reset() {
    for (int i = 0; i < (int)Key::COUNT; i++)
        s_down[i] = s_pressed_now[i] = false;
    std::fill(std::begin(s_holders), std::end(s_holders), 0);
#ifdef __EMSCRIPTEN__
    EM_ASM({
        var t = window.__ollinTextInput;
        if (t)
            t.reset();
    });
#endif
}

bool keyboard_pressed_any() {
    return s_pressed_any;
}

// Forgets the keys tracked as held that are no longer down, and tells the script.
static void release_keys(VM* vm, const Value& released) {
    for (int k = 0; k < (int)Key::COUNT; k++) {
        if (!s_down[k] || key_down((Key)k))
            continue;
        s_down[k] = false;
        const std::string name = released.is_callable() ? key_name((Key)k) : "";
        if (!name.empty())
            vm->call_value(released, Value(name));
    }
}

void keyboard_poll() {
    s_pressed_any = false;
    std::fill(std::begin(s_pressed_now), std::end(s_pressed_now), false);
    s_blocked = query_blocked();   // refreshed once per frame, and read by is_down without querying the DOM again
    VM* vm = VM::current();
    Value kbd = vm->get_global("keyboard");
    Value pressed, released, typed;
    if (kbd.is_map()) {
        pressed = kbd.map_get(Value(std::string("pressed")));
        released = kbd.map_get(Value(std::string("released")));
        typed = kbd.map_get(Value(std::string("typed")));
    }
    HostText host = host_text(typed.is_callable() || ui_wants_text());
    bool want_press = pressed.is_callable();

    if (s_blocked) {
        // The editor has focus, so the game no longer receives the keyboard. We RELEASE its keys
        // still tracked, so none stays stuck, and drain the press queue so
        // they are not replayed when input is unblocked.
        release_keys(vm, released);
        while (input_next_key() != Key::NONE) {
        }
        take_typed();
        return;
    }

    // The text of the frame. The input layer's queue is drained even without a callback, so that it does not hold what was typed
    // before the script asked, and even when the page's element is the source: both see the same keys, and reading both
    // would give every character twice.
    std::string text = take_typed();
    if (host.active)
        text = host.text;
    // A ui text field takes the text BEFORE the keys of the frame: the order between the two is lost, and "abc" then return
    // must not validate an empty draft.
    if (!text.empty() && ui_edit_text(text))
        text.clear();

    // This frame's presses, taken from the key queue, which is robust to timing. We drain it and
    // track the held state even without a keyboard.pressed callback, for keyboard.released's sake.
    Key key;
    while ((key = input_next_key()) != Key::NONE) {
        s_pressed_any = true;
        std::string name = key_name(key);
        if (name.empty())
            continue;
        // A ui text field takes the keys while it is edited: the program sees neither the press nor, later, a release.
        if (ui_edit_key(name))
            continue;
        s_down[(int)key] = s_pressed_now[(int)key] = true;
        if (want_press)
            vm->call_value(pressed, Value(name));
    }

    // The script's text comes after the presses it came from.
    if (!text.empty() && typed.is_callable())
        vm->call_value(typed, Value(text));

    // Releases: a key tracked as held that is no longer down. The state and not an event, which never comes for a key pressed
    // and released between two frames.
    release_keys(vm, released);
}

static Key key_named(std::string name) {
    for (char& c : name)
        c = (char)std::tolower((unsigned char)c);
    if (name == "enter")
        name = "return";
    for (int k = (int)Key::A; k < (int)Key::COUNT; k++) {
        if (!name.empty() && key_name((Key)k) == name)
            return (Key)k;
    }
    return Key::NONE;
}

bool keyboard_knows(const std::string& name) {
    return key_named(name) != Key::NONE;
}

static Value keyboard_callback(const char* name) {
    const Value kbd = VM::current()->get_global("keyboard");
    const Value fn = kbd.is_map() ? kbd.map_get(Value(std::string(name))) : Value{};
    return fn.is_callable() ? fn : Value{};
}

void keyboard_hold(const std::string& name) {
    const Key key = key_named(name);
    s_holders[(int)key]++;
    if (s_down[(int)key] || ui_edit_key(key_name(key)))
        return;
    s_down[(int)key] = true;
    const Value pressed = keyboard_callback("pressed");
    if (!pressed.is_nil())
        VM::current()->call_value(pressed, Value(key_name(key)));
}

void keyboard_let_go(const std::string& name) {
    int& holders = s_holders[(int)key_named(name)];
    holders = std::max(holders - 1, 0);
    release_keys(VM::current(), keyboard_callback("released"));
}

// The `keyboard` module exposes isDown(); the user additionally assigns
// keyboard.pressed / keyboard.released, read by keyboard_poll().
Value make_keyboard_module() {
    return MapBuilder()
        .fn("isDown", kbd_is_down)
        .fn("show", kbd_show)
        .fn("hide", kbd_hide)
        .fn("trace", kbd_trace)
        .fn("covered", kbd_covered)
        .fn("isUp", kbd_is_up)
        .done();
}
