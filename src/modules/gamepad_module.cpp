#include "gamepad_module.h"
#include "keyboard_module.h"
#include "module_utils.h"
#include "platform/input.h"
#include "value.h"
#include "vm.h"
#include <algorithm>
#include <cmath>
#include <stdexcept>
#include <string>

namespace {

constexpr int k_buttons = (int)PadButton::COUNT;

// By PadButton.
const char* const BUTTON_NAMES[k_buttons] = {"a",      "b",     "x",  "y",  "l1", "r1",   "l2",   "r2",
                                             "select", "start", "l3", "r3", "up", "down", "left", "right"};

struct DefaultKey {
    const char* button;
    const char* key;
};
const DefaultKey DEFAULT_KEYS[] = {
    {"up", "up"},   {"down", "down"}, {"left", "left"},    {"right", "right"},
    {"a", "space"}, {"b", "escape"},  {"start", "return"},
};

// The left stick holds the keys of the cross, apart from it: one may be let go while the other is held.
const PadButton STICK_WAYS[] = {PadButton::UP, PadButton::DOWN, PadButton::LEFT, PadButton::RIGHT};
constexpr int k_sources = k_buttons + 4;

// Two thresholds, or a stick held at the limit would press its key again and again.
constexpr float k_way_pressed = 0.5f;
constexpr float k_way_held = 0.4f;

// A stick that nobody touches does not come back exactly to the middle.
constexpr float k_dead_zone = 0.15f;

struct Told {
    uint32_t down = 0; // the sources the program knows to be down, 1 << source: the buttons, then the ways of the stick
    uint32_t muted = 0;          // those that were down before it started, until they are let go
    std::string keys[k_sources]; // the key that each one holds, which gamepad.keys may no longer say
};

Pad s_pads[k_max_pads];
Told s_told[k_max_pads];

// What is down in the first images was held before the program started. Not in the first one alone: on a computer the
// buttons are read at the end of an image, so the first one knows nothing of them.
constexpr int k_starting_frames = 2;
int s_starting = k_starting_frames;
bool s_pressed_any = false;

uint32_t sources_of(const Pad& pad, uint32_t told) {
    if (!pad.there)
        return 0;
    uint32_t down = pad.buttons;
    const float ways[4] = {-pad.left.y, pad.left.y, -pad.left.x, pad.left.x};
    for (int w = 0; w < 4; w++) {
        const uint32_t bit = 1u << (k_buttons + w);
        if (ways[w] > (told & bit ? k_way_held : k_way_pressed))
            down |= bit;
    }
    return down;
}

const char* source_name(int source) {
    return BUTTON_NAMES[source < k_buttons ? source : (int)STICK_WAYS[source - k_buttons]];
}

// The key that gamepad.keys gives to a button now, "" for none. A program that never names `gamepad` has no such module,
// and it is the very one that is played with the usual keys.
std::string key_of(const Value& module, const char* button) {
    if (!module.is_map()) {
        for (const DefaultKey& k : DEFAULT_KEYS) {
            if (std::string(button) == k.button)
                return k.key;
        }
        return "";
    }
    const Value keys = module.map_get(Value(std::string("keys")));
    if (keys.is_nil())
        return "";
    if (!keys.is_map())
        throw std::runtime_error(std::string("gamepad.keys: expected a map of buttons to keys, got ") +
                                 keys.type_name());
    const Value key = keys.map_get(Value(std::string(button)));
    if (key.is_nil())
        return "";
    if (!key.is_string() || !keyboard_knows(key.as_string()))
        throw std::runtime_error(std::string("gamepad.keys.") + button + ": expected the name of a key, got " +
                                 (key.is_string() ? "\"" + key.as_string() + "\"" : std::string(key.type_name())));
    return key.as_string();
}

void tell(VM* vm, const Value& module, const char* callback, int source, int pad) {
    if (source >= k_buttons || !module.is_map())
        return;
    const Value fn = module.map_get(Value(std::string(callback)));
    if (fn.is_callable())
        vm->call_value(fn, Value(std::string(BUTTON_NAMES[source])), Value((int64_t)(pad + 1)));
}

// The controllers a reading is about: from the one the script names, or all of them.
struct Places {
    int first = 0;
    int last = k_max_pads - 1;
};

Places places_arg(CallCtx& ctx, int i, const char* fn) {
    if (i >= ctx.argc || ctx.args[i].is_nil())
        return {};
    const int id = (int)whole_arg(ctx.args, ctx.argc, i, fn, "number of a controller", 1, k_max_pads);
    return {id - 1, id - 1};
}

bool left_side(CallCtx& ctx, const char* fn) {
    if (ctx.argc < 1 || ctx.args[0].is_nil())
        return true;
    const std::string& side = str_arg(ctx.args, ctx.argc, 0, fn);
    if (side != "left" && side != "right")
        throw std::runtime_error(std::string(fn) + ": expected \"left\" or \"right\", got \"" + side + "\"");
    return side == "left";
}

int pad_list(CallCtx& ctx) {
    Value list = Value::make_array();
    for (int i = 0; i < k_max_pads; i++) {
        if (!s_pads[i].there)
            continue;
        Value pad = Value::make_map();
        pad.map_set(Value(std::string("id")), Value((int64_t)(i + 1)));
        pad.map_set(Value(std::string("name")), Value(input_pad_name(i)));
        list.array_push(pad);
    }
    return ctx.ret(list);
}

int pad_is_down(CallCtx& ctx) {
    const std::string& name = str_arg(ctx.args, ctx.argc, 0, "gamepad.isDown");
    const auto* found = std::find(std::begin(BUTTON_NAMES), std::end(BUTTON_NAMES), name);
    if (found == std::end(BUTTON_NAMES)) {
        std::string names;
        for (const char* known : BUTTON_NAMES)
            names += (names.empty() ? "" : ", ") + std::string(known);
        throw std::runtime_error("gamepad.isDown: unknown button \"" + name + "\" (" + names + ")");
    }
    const Places places = places_arg(ctx, 1, "gamepad.isDown");
    bool down = false;
    for (int i = places.first; i <= places.last; i++)
        down = down || (s_pads[i].buttons & (1u << (found - std::begin(BUTTON_NAMES))));
    return ctx.ret(Value::make_bool(down));
}

int pad_stick(CallCtx& ctx) {
    const bool left = left_side(ctx, "gamepad.stick");
    const Places places = places_arg(ctx, 1, "gamepad.stick");
    Vec2 at{};
    float far = 0.0f; // of several controllers, the stick that is pushed the furthest
    for (int i = places.first; i <= places.last; i++) {
        const Vec2 stick = left ? s_pads[i].left : s_pads[i].right;
        const float d = std::hypot(stick.x, stick.y);
        if (d > far) {
            far = d;
            at = stick;
        }
    }
    // From 0 at the edge of the dead zone, not from a step, and never beyond 1: many sticks go further in the corners.
    const float push = std::clamp((far - k_dead_zone) / (1.0f - k_dead_zone), 0.0f, 1.0f);
    const float scale = push > 0.0f ? push / far : 0.0f;
    ctx.set_result(0, Value((double)(at.x * scale)));
    ctx.set_result(1, Value((double)(at.y * scale)));
    return 2;
}

int pad_trigger(CallCtx& ctx) {
    const bool left = left_side(ctx, "gamepad.trigger");
    const Places places = places_arg(ctx, 1, "gamepad.trigger");
    float pull = 0.0f;
    for (int i = places.first; i <= places.last; i++)
        pull = std::max(pull, left ? s_pads[i].l2 : s_pads[i].r2);
    return ctx.ret(Value((double)std::min(pull, 1.0f)));
}

} // namespace

void gamepad_begin_frame() {
    input_pads(s_pads);
}

void gamepad_poll() {
    s_pressed_any = false;
    VM* vm = VM::current();
    const Value module = vm->get_global("gamepad");
    for (int p = 0; p < k_max_pads; p++) {
        Told& told = s_told[p];
        const uint32_t down = sources_of(s_pads[p], told.down | told.muted);
        told.muted = s_starting > 0 ? down : told.muted & down;
        const uint32_t now = down & ~told.muted;
        // Each one is noted before its callbacks, which may fail or ask for the state.
        for (int source = 0; source < k_sources; source++) {
            const uint32_t bit = 1u << source;
            if (!((now ^ told.down) & bit))
                continue;
            told.down ^= bit;
            if (now & bit) {
                s_pressed_any = true;
                told.keys[source] = key_of(module, source_name(source));
                if (!told.keys[source].empty())
                    keyboard_hold(told.keys[source]);
                tell(vm, module, "pressed", source, p);
            } else {
                const std::string key = std::move(told.keys[source]);
                told.keys[source].clear();
                if (!key.empty())
                    keyboard_let_go(key);
                tell(vm, module, "released", source, p);
            }
        }
    }
    s_starting = std::max(s_starting - 1, 0);
}

bool gamepad_pressed_any() {
    return s_pressed_any;
}

void gamepad_reset() {
    for (int p = 0; p < k_max_pads; p++) {
        s_pads[p] = Pad{};
        s_told[p] = Told{};
    }
    s_starting = k_starting_frames;
}

Value make_gamepad_module() {
    Value keys = Value::make_map();
    for (const DefaultKey& k : DEFAULT_KEYS)
        keys.map_set(Value(std::string(k.button)), Value(std::string(k.key)));
    return MapBuilder()
        .fn("list", pad_list)
        .fn("isDown", pad_is_down)
        .fn("stick", pad_stick)
        .fn("trigger", pad_trigger)
        .set("keys", keys)
        .done();
}
