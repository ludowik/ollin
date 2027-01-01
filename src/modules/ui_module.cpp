#include "ui_module.h"
#include "graphics_internal.h"
#include "keyboard_module.h"
#include "platform/input.h"
#include "platform/window.h"
#include "module_utils.h"
#include "ui_text_edit.h"
#include "vm.h"
#include <raylib.h>
#include "engine_font.h"
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <string>
#include <vector>

// The `ui` module: widgets drawn by the ENGINE.
// A stack anchored to the top right of the drawing area. No DOM dependency: the same code serves the
// native build, Xvfb and the playground.
//
//   ui.button("Replay", replay)
//   ui.checkbox("Grid", ref grid [, onChange])
//   ui.textField("Name", ref name [, maxLength] [, placeholder] [, onSubmit])
//   var settings = ui.menu("Settings")   -- a container, with the same methods
//   ui.show(settings)                    -- replaces the global menu on display
//   ui.back()                            -- goes up one level
//
// The MODEL: a widget is declared ONCE, at file level or in setup(); the engine keeps it, draws it and
// hit-tests it every frame. Nothing to call from draw().
//
// OPENING: at startup the interface is CLOSED, reduced to a three-bar handle in the corner. Clicking
// it unfolds the menu on display, whose header row carries the handle and the title; clicking that
// header closes it again. From a script: ui.open([menu]), ui.close(), ui.toggle(); ui.show(menu) also
// unfolds, since showing means making visible.
//
// NAVIGATION: one menu is on display at a time. s_nav is the current stack — s_nav[0] is the global
// menu, the implicit root by default, and the rest is the descent into submenus. Clicking a submenu
// pushes, the "<" row pops. An opened list is a level of the stack too — current_menu() can designate
// a LIST node — and choosing an item pops it.
//
// TEXT ENTRY: a click on a text field starts an EDIT. The text typed goes into a draft, not into the variable: return (or a
// click anywhere else) validates and writes the variable, escape cancels. While editing, keyboard_poll hands the text and
// the control keys to ui_edit_text / ui_edit_key instead of the script's callbacks (see ui_editing in ui_module.h).
//
// The click is handled BEFORE mouse_poll (see ui_poll), so clicking a widget does not also fire the
// script's mouse.pressed.

namespace {

struct Node {
    // TEXT_FIELD is the "label  text" row: its text is edited in place.
    // LIST is the "label: selection" row; LIST_ITEM is a row of the opened list, generated at opening
    // time as a child of the LIST node: an ordinary row of the stack, with a round mark of its own
    // and a click that selects it.
    enum Kind { BUTTON, CHECKBOX, SLIDER, MENU, LIST, LIST_ITEM, TEXT_FIELD };
    Kind kind = BUTTON;
    std::string label;
    Value action;      // a button: the function called on a click
    Value target;      // a checkbox, slider, list or text field: the reference (`ref x`) to the bound variable
    Value on_change;   // a checkbox, slider or list: an optional function called after a change; a text field: called with the text when validated
    size_t max_chars = 0;      // a text field: the limit in characters, 0 = none
    std::string placeholder;   // a text field: shown while the text is empty
    double vmin = 0.0;     // slider: the range's bounds
    double vmax = 1.0;
    double vdefault = 0.0; // a slider: the value to use when the bound variable is nil
    bool integral = false; // a slider: integer bounds give an integer value
    Value source;      // a list: the array, map or enum the items come from
    Value item;        // a list item: the value, or the key, the selection returns
    std::vector<int> children;   // a menu: the slots of its content, in declaration order
    int parent = -1;
    uint32_t gen = 1;   // incremented on release, which makes a stale handle detectable
    bool alive = false;
    // Geometry of the last frame drawn, reused by the hit test so that the clickable area is EXACTLY
    // what is displayed.
    Rectangle box = {0, 0, 0, 0};
};

// A table with stable identities: a handle carries {slot, gen} and never a pointer, since the vector
// reallocates as soon as a widget is declared from a callback.
std::vector<Node> s_nodes;
std::vector<int> s_free;
int s_root = -1;
std::vector<int> s_nav;
Rectangle s_back_box = {0, 0, 0, 0};   // the back row of the frame that was drawn
// The interface is CLOSED at startup, reduced to a handle in the corner, so it does not hide the scene
// of a program that only uses it occasionally.
bool s_open = false;
Rectangle s_head_box = {0, 0, 0, 0};   // the closed handle, or the open head row
// The slider being dragged: tracking spans several frames, so the node is remembered by identity — a
// slot alone could have been recycled between two frames.
int s_drag = -1;
uint32_t s_drag_gen = 0;
// The text field being edited, by identity like the slider above, and its draft. -1 = no edit.
int s_edit = -1;
uint32_t s_edit_gen = 0;
std::string s_edit_text;
double s_edit_blink = 0.0;   // when the cursor last moved: it shows solid for a moment, then blinks

bool node_alive(int slot, uint32_t gen) {
    return slot >= 0 && slot < (int)s_nodes.size() && s_nodes[slot].alive && s_nodes[slot].gen == gen;
}

int alloc_node(Node::Kind kind, const std::string& label, int parent) {
    int slot;
    if (!s_free.empty()) {
        slot = s_free.back();
        s_free.pop_back();
    } else {
        s_nodes.push_back(Node{});
        slot = (int)s_nodes.size() - 1;
    }
    Node& n = s_nodes[slot];
    uint32_t gen = n.gen;
    n = Node{};
    n.gen = gen;
    n.alive = true;
    n.kind = kind;
    n.label = label;
    n.parent = parent;
    if (parent >= 0)
        s_nodes[parent].children.push_back(slot);
    return slot;
}

// Kills a node where it stands: a stale handle is detected by the generation, and the Values it held are
// released (a removed list must not keep its source alive). `parent` is left alone, so a dead row that a
// draw loop still holds can read its parent's slot, which is always within the table.
void kill_node(Node& n) {
    n.alive = false;
    n.gen++;
    n.action = Value{};
    n.target = Value{};
    n.on_change = Value{};
    n.source = Value{};
    n.item = Value{};
    n.children.clear();
    n.label.clear();
    n.placeholder.clear();
    // The rectangle too: a draw loop interrupted by a script that clears the interface still holds the
    // slots it was about to paint, and a dead row must paint (and hit-test) nothing.
    n.box = {0, 0, 0, 0};
}

void free_subtree(int slot) {
    std::vector<int> kids = s_nodes[slot].children;
    for (int k : kids)
        free_subtree(k);
    kill_node(s_nodes[slot]);
    s_free.push_back(slot);
}

int ui_root() {
    if (s_root < 0 || !s_nodes[s_root].alive)
        s_root = alloc_node(Node::MENU, std::string(), -1);
    return s_root;
}

// The stack must never point at a freed menu: after a removal it is truncated to the first ancestor
// still alive, otherwise we would display nothing at all.
void prune_nav() {
    size_t keep = 0;
    while (keep < s_nav.size() && s_nodes[s_nav[keep]].alive)
        keep++;
    s_nav.resize(keep);
    if (s_nav.empty())
        s_nav.push_back(ui_root());
}

void open_list(int slot);

int current_menu() {
    if (s_nav.empty())
        s_nav.push_back(ui_root());
    return s_nav.back();
}

// Script-side handles: a native class instance carrying {slot, gen}.

Value element_class();

int handle_slot(const Value& self, const char* fn) {
    uint32_t gen;
    int slot = read_slot_handle(self, element_class(), fn, "a ui element", gen);
    if (!node_alive(slot, gen))
        throw std::runtime_error(std::string(fn) + ": this ui element has been removed");
    return slot;
}

int menu_slot(const Value& self, const char* fn) {
    int slot = handle_slot(self, fn);
    if (s_nodes[slot].kind != Node::MENU)
        throw std::runtime_error(std::string(fn) + ": this ui element is not a menu");
    return slot;
}

Value make_handle(int slot) {
    return make_slot_handle(element_class(), slot, s_nodes[slot].gen);
}

// The appearance lives here: colours, thicknesses and proportions. The font is a FRACTION of the drawing
// area's height, as in the joystick example, and every other size a multiple of the font: the canvas is
// in physical pixels — several per display pixel on mobile — so fixed sizes would give an interface
// unreadable there and enormous elsewhere. (The rendering still holds a few shapes inline: the
// segment counts of the rounded rectangles and the proportions of the round list mark.)
struct Style {
    Color bg;
    Color bg_hover;
    Color border;     // the discreet outline of the checkboxes and of the round list marks
    Color text;
    Color text_dim;   // a slider's value, a sub-menu's chevron
    Color accent;     // a ticked box, and the filled part of a track
    Color track;      // the background of a slider's track
    float round;      // the rows' corner radius, 0 = square corners
    float border_thick;
    float font_frac;  // the font, as a fraction of the area's height
    float font_min;   // below this it is unreadable, whatever the area
    float pad_frac;   // the inner padding, as a fraction of the font
    float row_frac;   // a row's height
    float slider_row_frac;   // the height of a slider row: the label plus the track
    float gap_frac;   // the gap between two rows
    float margin_frac;// the margin at the area's edge
    float box_frac;   // the side of a checkbox's square
    float check_inset;// the fill's inset within the square, as a fraction of it
    float track_frac; // the track's thickness
    float bar_thick_frac;  // the thickness of one bar of the handle, as a fraction of the square
    float bar_gap_frac;    // the gap between two bars (0.124 × 21.6 is about 2 px of separation
                           // for a 600 px tall area; see metrics)
    float bar_width_frac;  // the bars' width, as a fraction of the square
    float field_frac;      // the width of a text field's text area, in fonts
    float cursor_frac;     // the width of the text cursor, as a fraction of the font
};

const Style STYLE = {
    {46, 51, 63, 238},     // bg
    {64, 71, 86, 248},     // bg_hover
    {96, 104, 122, 255},   // border
    {232, 235, 242, 255},  // text
    {148, 156, 174, 255},  // text_dim
    {94, 162, 255, 255},   // accent
    {14, 15, 19, 255},     // track
    0.34f,                 // round
    1.0f,                  // border_thick
    0.020f,                // font_frac
    9.0f,                  // font_min
    0.72f,                 // pad_frac
    1.8f,                  // row_frac
    2.45f,                 // slider_row_frac
    0.22f,                 // gap_frac
    0.9f,                  // margin_frac
    1.45f,                 // box_frac
    0.26f,                 // check_inset
    0.26f,                 // track_frac
    0.105f,                // bar_thick_frac
    0.124f,                // bar_gap_frac
    0.5f,                  // bar_width_frac
    9.0f,                  // field_frac
    0.09f,                 // cursor_frac
};

const char* CHEVRON = ">";
const char* BACK_MARK = "<";

struct Metrics {
    float font;
    float pad;
    float row;
    float slider_row;
    float gap;
    float margin;
    float box;
    float track;
};

Metrics metrics() {
    float h = (float)gfx_logical_height();
    Metrics m;
    m.font = h * STYLE.font_frac;
    if (m.font < STYLE.font_min)
        m.font = STYLE.font_min;
    m.pad = m.font * STYLE.pad_frac;
    m.row = m.font * STYLE.row_frac;
    m.slider_row = m.font * STYLE.slider_row_frac;
    m.gap = m.font * STYLE.gap_frac;
    m.margin = m.font * STYLE.margin_frac;
    m.box = m.font * STYLE.box_frac;
    m.track = m.font * STYLE.track_frac;
    return m;
}

// Widgets are always drawn with the engine's default font, whatever font the script chose for its own
// drawing: the interface keeps its appearance no matter what the program does.
int ui_font() {
    return engine_font_default();
}

float text_width(const std::string& text, float font_size) {
    if (!engine_font_usable(ui_font()))
        return (float)text.size() * font_size * 0.5f;   // no canvas: an estimate
    return engine_text_size(ui_font(), text.c_str(), font_size).x;
}

// Label of the back row: "<" followed by the parent menu, the root being anonymous.
std::string back_label() {
    if (s_nav.size() < 2)
        return std::string();
    const std::string& parent = s_nodes[s_nav[s_nav.size() - 2]].label;
    return parent.empty() ? std::string(BACK_MARK) : std::string(BACK_MARK) + " " + parent;
}

// Slider: the bound variable is the ONLY source of truth.
// The node does not remember the current value: it is read from the variable every frame, so the
// script can write it itself and the slider follows.
double slider_value(const Value& target, double vmin, double vmax, double vdefault) {
    Value v = ref_get(target);
    double d = v.is_number() ? v.as_num() : vdefault;
    if (d < vmin)
        return vmin;
    if (d > vmax)
        return vmax;
    return d;
}

std::string slider_text(double value, bool integral) {
    char buf[32];
    if (integral)
        snprintf(buf, sizeof(buf), "%lld", (long long)llround(value));
    else
        snprintf(buf, sizeof(buf), "%.2f", value);
    return std::string(buf);
}

// Writes the value when it changed, then notifies. The comparison is against the variable's RAW
// content and never against the clamped value: otherwise a variable out of range — 20 for a 1..10
// slider — would stay as it is, since dragging onto the stop would never write. Nothing identical is
// written, or holding the handle still would call the callback every frame.
void slider_set(const Value& target, const Value& on_change, double value, bool integral) {
    Value current = ref_get(target);
    if (current.is_number() && current.as_num() == value)
        return;
    Value v = integral ? Value((int64_t)llround(value)) : Value(value);
    ref_set(target, v);
    if (on_change.is_callable())
        VM::current()->call_value(on_change, v);
}

// Label of the item a list has selected. The target is passed by COPY, because reading a reference
// runs a script getter, which can reallocate s_nodes.
std::string list_text(const Value& target) {
    Value cur = ref_get(target);
    return cur.is_nil() ? std::string("—") : value_to_string(cur);
}

// Language-level value equality, the one used for map keys: an integer and a float of the same value
// are identical, and strings compare by interned pointer.
bool same_item(const Value& a, const Value& b) {
    return ValueEqual{}(a, b);
}

float row_height(Node::Kind kind, const Metrics& m) {
    return kind == Node::SLIDER ? m.slider_row : m.row;
}

// The slider's usable span: it is what turns an abscissa into a value, both when drawing and when
// clicking — one single truth, so the handle really is where one thinks one is clicking.
Rectangle slider_track(const Rectangle& rect, const Metrics& m) {
    return {rect.x + m.pad, rect.y + rect.height - m.pad - m.track, rect.width - 2 * m.pad, m.track};
}

// Width shared by every row: that of the widest, so the stack lines up.
float stack_width(const Metrics& m, const std::vector<int>& rows) {
    float widest = text_width(back_label(), m.font);
    // Header row: the handle plus the title of the menu on display.
    float head = m.row + text_width(s_nodes[current_menu()].label, m.font);
    if (head > widest)
        widest = head;
    for (int slot : rows) {
        // A getter run for an earlier row can have called ui.clear: the rows left are dead.
        if (!s_nodes[slot].alive)
            continue;
        // Fields are COPIED, with no reference into the node: a list's width needs the selected
        // value, and reading it runs a script getter, which can declare a widget and reallocate
        // s_nodes.
        Node::Kind kind = s_nodes[slot].kind;
        float need = text_width(s_nodes[slot].label, m.font);
        if (kind == Node::CHECKBOX || kind == Node::LIST_ITEM)
            need += m.box + m.pad;   // a checkbox, or the mark of the item selected
        if (kind == Node::MENU)
            need += m.pad + text_width(CHEVRON, m.font);
        if (kind == Node::SLIDER) {
            // Room for the value shown on the right: the wider of the two bounds.
            bool integral = s_nodes[slot].integral;
            float vw = text_width(slider_text(s_nodes[slot].vmin, integral), m.font);
            float vmaxw = text_width(slider_text(s_nodes[slot].vmax, integral), m.font);
            need += m.pad + (vmaxw > vw ? vmaxw : vw);
        }
        if (kind == Node::LIST) {
            Value target = s_nodes[slot].target;
            need += m.pad + text_width(list_text(target), m.font);
        }
        if (kind == Node::TEXT_FIELD)
            need += m.pad + m.font * STYLE.field_frac;   // fixed, so the stack does not move while one types
        if (need > widest)
            widest = need;
    }
    return widest + 2.0f * m.pad;
}

// The target is taken by COPY and never from s_nodes: reading a reference calls a script getter,
// which can declare a widget and reallocate the table.
bool checkbox_state(const Value& target) {
    return holds(ref_get(target));
}

// Toggling a checkbox: writes the bound variable then notifies. The same copy requirement applies.
void toggle_checkbox(const Value& target, const Value& on_change) {
    Value state = Value::make_bool(!checkbox_state(target));
    ref_set(target, state);
    if (on_change.is_callable())
        VM::current()->call_value(on_change, state);
}

// The text a text field's variable holds. The target is taken by COPY, as everywhere a reference is read.
std::string text_field_value(const Value& target) {
    Value v = ref_get(target);
    return v.is_string() ? v.as_string() : std::string();
}

void end_edit() {
    s_edit = -1;
    s_edit_text.clear();
    keyboard_hide();
}

// An edit lasts only while its field is on display: removed, the interface folded or another menu shown ends it.
bool edit_on_display() {
    return s_edit >= 0 && node_alive(s_edit, s_edit_gen) && s_open && s_nodes[s_edit].parent == current_menu();
}

void begin_edit(int slot) {
    Value target = s_nodes[slot].target;
    uint32_t gen = s_nodes[slot].gen;
    std::string text = text_field_value(target);   // runs script code, which can remove the field
    if (!node_alive(slot, gen))
        return;
    s_edit = slot;
    s_edit_gen = gen;
    s_edit_text = text;
    s_edit_blink = window_time();
    keyboard_show();
}

// Writes the draft to the variable, then notifies. The edit ends FIRST: the callback can start another one.
void commit_edit() {
    Value target = s_nodes[s_edit].target;
    Value on_submit = s_nodes[s_edit].on_change;
    Value text(s_edit_text);
    end_edit();
    ref_set(target, text);
    if (on_submit.is_callable())
        VM::current()->call_value(on_submit, text);
}

} // namespace


// A declaration reads ITS arguments into locals before the first call that can run script code (a
// reference's getter or setter, a __str): that code can grow the register file, and `args` would then
// dangle. The parent is resolved AFTER such calls too — the same code can remove the menu the widget is
// declared in, or call ui.clear — so `parent_menu` is a handle taken by value (nil for the root menu).
static int resolve_parent(const Value& parent_menu, const char* fn) {
    if (parent_menu.is_nil())
        return ui_root();
    return menu_slot(parent_menu, fn);
}

static int add_button(CallCtx& ctx, const Value* args, int argc, Value parent_menu, const char* fn) {
    ui_check_button_args(args, argc);
    std::string label = args[0].as_string();
    Value action = args[1];
    int slot = alloc_node(Node::BUTTON, label, resolve_parent(parent_menu, fn));
    s_nodes[slot].action = action;
    return ctx.ret(make_handle(slot));
}

static int add_checkbox(CallCtx& ctx, const Value* args, int argc, Value parent_menu, const char* fn) {
    ui_check_checkbox_args(args, argc);
    std::string label = args[0].as_string();
    Value target = args[1];
    Value on_change = argc > 2 ? args[2] : Value{};
    int slot = alloc_node(Node::CHECKBOX, label, resolve_parent(parent_menu, fn));
    s_nodes[slot].target = target;
    s_nodes[slot].on_change = on_change;
    return ctx.ret(make_handle(slot));
}

static int add_slider(CallCtx& ctx, const Value* args, int argc, Value parent_menu, const char* fn) {
    ui_check_slider_args(args, argc);
    std::string label = args[0].as_string();
    Value target = args[1];
    Value vmin = args[2];
    Value vmax = args[3];
    Value vdefault = ui_slider_default(args, argc);
    Value on_change;
    for (int i = 4; i < argc; ++i) {
        if (args[i].is_callable())
            on_change = args[i];
    }
    // EVERYTHING that calls into the script — here reading and writing the reference — happens BEFORE
    // the node is allocated: a getter can declare a widget, hence reallocate s_nodes, and a reference
    // obtained before the call would then point at freed memory. From here on `args` is not read.
    ui_slider_init(target, vdefault);
    // The slider is an INTEGER one only when the bounds AND the starting value are: otherwise a 0..1
    // slider driving a floating factor would round to 0 or 1.
    bool integral = vmin.is_integer() && vmax.is_integer() && ref_get(target).is_integer();
    int slot = alloc_node(Node::SLIDER, label, resolve_parent(parent_menu, fn));
    Node& n = s_nodes[slot];
    n.target = target;
    n.vmin = vmin.as_num();
    n.vmax = vmax.as_num();
    n.vdefault = vdefault.as_num();
    n.integral = integral;
    n.on_change = on_change;
    return ctx.ret(make_handle(slot));
}

// A list is SINGLE-selection: the row shows the selected item, and a click opens the list — through
// the submenu machinery — to choose another. The items are NOT generated here but at opening time, so
// the list follows changes to its source without recomputing anything per frame.
static int add_list(CallCtx& ctx, const Value* args, int argc, Value parent_menu, const char* fn) {
    ui_check_list_args(args, argc);
    std::string label = args[0].as_string();
    Value source = args[1];
    Value target = args[2];
    Value on_change = argc > 3 ? args[3] : Value{};
    ui_list_init(target, source);   // calls the script (getter/setter), hence BEFORE allocating the node
    int slot = alloc_node(Node::LIST, label, resolve_parent(parent_menu, fn));
    s_nodes[slot].source = source;
    s_nodes[slot].target = target;
    s_nodes[slot].on_change = on_change;
    return ctx.ret(make_handle(slot));
}

static int add_text_field(CallCtx& ctx, const Value* args, int argc, Value parent_menu, const char* fn) {
    ui_check_text_field_args(args, argc);
    std::string label = args[0].as_string();
    Value target = args[1];
    UiTextFieldOptions options = ui_text_field_options(args, argc);
    ui_text_init(target);   // calls the script (getter/setter), hence BEFORE allocating the node
    int slot = alloc_node(Node::TEXT_FIELD, label, resolve_parent(parent_menu, fn));
    Node& n = s_nodes[slot];
    n.target = target;
    n.on_change = options.on_submit;
    n.max_chars = options.max_chars;
    n.placeholder = options.placeholder;
    return ctx.ret(make_handle(slot));
}

static int add_menu(CallCtx& ctx, const Value* args, int argc, Value parent_menu, const char* fn) {
    ui_check_menu_args(args, argc);
    std::string label = args[0].as_string();
    int slot = alloc_node(Node::MENU, label, resolve_parent(parent_menu, fn));
    return ctx.ret(make_handle(slot));
}

static int ui_button(CallCtx& ctx) {
    return add_button(ctx, ctx.args, ctx.argc, Value{}, "ui.button");
}

static int ui_checkbox(CallCtx& ctx) {
    return add_checkbox(ctx, ctx.args, ctx.argc, Value{}, "ui.checkbox");
}

static int ui_slider(CallCtx& ctx) {
    return add_slider(ctx, ctx.args, ctx.argc, Value{}, "ui.slider");
}

static int ui_list(CallCtx& ctx) {
    return add_list(ctx, ctx.args, ctx.argc, Value{}, "ui.list");
}

static int ui_text_field(CallCtx& ctx) {
    return add_text_field(ctx, ctx.args, ctx.argc, Value{}, "ui.textField");
}

static int ui_menu(CallCtx& ctx) {
    return add_menu(ctx, ctx.args, ctx.argc, Value{}, "ui.menu");
}

// A menu's methods: the receiver is args[0], the user arguments follow.

static int menu_button(CallCtx& ctx) {
    menu_slot(ctx.args[0], "menu.button");
    return add_button(ctx, ctx.args + 1, ctx.argc - 1, ctx.args[0], "menu.button");
}

static int menu_checkbox(CallCtx& ctx) {
    menu_slot(ctx.args[0], "menu.checkbox");
    return add_checkbox(ctx, ctx.args + 1, ctx.argc - 1, ctx.args[0], "menu.checkbox");
}

static int menu_slider(CallCtx& ctx) {
    menu_slot(ctx.args[0], "menu.slider");
    return add_slider(ctx, ctx.args + 1, ctx.argc - 1, ctx.args[0], "menu.slider");
}

static int menu_list(CallCtx& ctx) {
    menu_slot(ctx.args[0], "menu.list");
    return add_list(ctx, ctx.args + 1, ctx.argc - 1, ctx.args[0], "menu.list");
}

static int menu_text_field(CallCtx& ctx) {
    menu_slot(ctx.args[0], "menu.textField");
    return add_text_field(ctx, ctx.args + 1, ctx.argc - 1, ctx.args[0], "menu.textField");
}

static int menu_menu(CallCtx& ctx) {
    menu_slot(ctx.args[0], "menu.menu");
    return add_menu(ctx, ctx.args + 1, ctx.argc - 1, ctx.args[0], "menu.menu");
}


// element.open() unfolds this menu — or this list — from the menu on display, which is also what a
// click on its row does. It pushes, so ui.back() goes back.
static int menu_open(CallCtx& ctx) {
    Value self = ctx.args[0];   // read before open_list, which can run script code (a __str)
    int slot = handle_slot(self, "menu.open");
    Node::Kind kind = s_nodes[slot].kind;
    if (kind == Node::LIST) {
        open_list(slot);
    } else if (kind == Node::MENU) {
        s_nav.push_back(slot);
    } else {
        throw std::runtime_error("menu.open: this ui element is neither a menu nor a list");
    }
    return ctx.ret(self);
}

// field.edit() starts editing this field, unfolding the interface on the menu that holds it. On a phone the keyboard
// only comes if a tap is going on (see docs/lib/pg-text-input.js): from a click callback, not from setup().
static int field_edit(CallCtx& ctx) {
    Value self = ctx.args[0];
    int slot = handle_slot(self, "field.edit");
    if (s_nodes[slot].kind != Node::TEXT_FIELD)
        throw std::runtime_error("field.edit: this ui element is not a text field");
    std::vector<int> chain;
    for (int p = s_nodes[slot].parent; p >= 0; p = s_nodes[p].parent)
        chain.push_back(p);
    s_nav.assign(chain.rbegin(), chain.rend());
    s_open = true;
    begin_edit(slot);
    return ctx.ret(self);
}

// ui.show(menu) replaces the global menu on display and resets the navigation stack, so ui.back() does
// not go back through it. ui.show(nil) returns to the root menu.
static int ui_show(CallCtx& ctx) {
    int slot;
    if (ctx.argc < 1 || ctx.args[0].is_nil())
        slot = ui_root();
    else
        slot = menu_slot(ctx.args[0], "ui.show");
    s_nav.clear();
    s_nav.push_back(slot);
    s_open = true;   // showing implies unfolding
    return ctx.ret(Value{});
}

// ui.open([menu]) unfolds the interface, on the given menu when one is passed.
static int ui_open(CallCtx& ctx) {
    if (ctx.argc > 0 && !ctx.args[0].is_nil()) {
        int slot = menu_slot(ctx.args[0], "ui.open");
        s_nav.clear();
        s_nav.push_back(slot);
    }
    s_open = true;
    return ctx.ret(Value{});
}

// ui.close() folds the interface back to its handle, without changing the menu on display.
static int ui_close(CallCtx& ctx) {
    s_open = false;
    return ctx.ret(Value{});
}

static int ui_toggle(CallCtx& ctx) {
    s_open = !s_open;
    return ctx.ret(Value{});
}

// ui.back() goes up one level; it has no effect on the global menu, whose stack has one entry.
static int ui_back(CallCtx& ctx) {
    if (s_nav.size() > 1)
        s_nav.pop_back();
    return ctx.ret(Value{});
}

static int ui_current(CallCtx& ctx) {
    return ctx.ret(make_handle(current_menu()));
}


static int element_remove(CallCtx& ctx) {
    int slot = handle_slot(ctx.args[0], "remove");
    if (slot == s_root)
        throw std::runtime_error("remove: the root menu cannot be removed");
    int parent = s_nodes[slot].parent;
    if (parent >= 0) {
        std::vector<int>& kids = s_nodes[parent].children;
        for (size_t i = 0; i < kids.size(); ++i) {
            if (kids[i] == slot) {
                kids.erase(kids.begin() + i);
                break;
            }
        }
    }
    free_subtree(slot);
    prune_nav();
    return ctx.ret(Value{});
}

static int menu_clear(CallCtx& ctx) {
    int slot = menu_slot(ctx.args[0], "menu.clear");
    std::vector<int> kids = s_nodes[slot].children;
    s_nodes[slot].children.clear();
    for (int k : kids)
        free_subtree(k);
    prune_nav();
    return ctx.ret(ctx.args[0]);
}

// ui.clear() empties EVERYTHING and restores the root menu; every handle becomes stale.
static int ui_clear(CallCtx& ctx) {
    ui_reset();
    return ctx.ret(Value{});
}

namespace {

Value make_element_class() {
    return MapBuilder(Value::make_class("UiElement"))
        .fn("button", menu_button)
        .fn("checkbox", menu_checkbox)
        .fn("slider", menu_slider)
        .fn("list", menu_list)
        .fn("textField", menu_text_field)
        .fn("menu", menu_menu)
        .fn("open", menu_open)
        .fn("edit", field_edit)
        .fn("clear", menu_clear)
        .fn("remove", element_remove)
        .done();
}

Value element_class() {
    static Value cls = make_element_class();
    return cls;
}

} // namespace


// The nodes are KILLED where they stand, not erased: their generation goes up, so a handle from before
// is stale for good (a cleared table would start every slot again at generation 1, and an old handle
// would then designate a stranger's widget), and a loop that was reading the table while a script getter
// called ui.clear still finds valid, dead nodes under its feet.
void ui_reset() {
    s_free.clear();
    for (size_t i = 0; i < s_nodes.size(); i++) {
        kill_node(s_nodes[i]);
        s_free.push_back((int)i);
    }
    s_nav.clear();
    s_root = -1;
    s_back_box = {0, 0, 0, 0};
    s_head_box = {0, 0, 0, 0};
    s_open = false;
    s_drag = -1;
    if (s_edit >= 0)
        end_edit();
}

namespace {

// Computes the geometry of the displayed rows and stores it in each node. Called by the rendering; the
// hit test reuses those rectangles, so there is a single truth.
void layout(const Metrics& m, const std::vector<int>& rows) {
    float right = (float)gfx_logical_width() - m.margin;
    float y = m.margin + (float)window_safe_top();
    s_back_box = {0, 0, 0, 0};
    if (!s_open) {
        s_head_box = {right - m.row, y, m.row, m.row};
        return;
    }
    float w = stack_width(m, rows);
    float x = right - w;
    s_head_box = {x, y, w, m.row};
    y += m.row + m.gap;
    if (s_nav.size() > 1) {
        s_back_box = {x, y, w, m.row};
        y += m.row + m.gap;
    }
    for (int slot : rows) {
        float h = row_height(s_nodes[slot].kind, m);
        s_nodes[slot].box = {x, y, w, h};
        y += h + m.gap;
    }
}

void draw_row(const Rectangle& rect, bool hover) {
    DrawRectangleRounded(rect, STYLE.round, 8, hover ? STYLE.bg_hover : STYLE.bg);
}

// Three bars drawn by hand: the default font has no menu glyph, and a drawn shape follows the style
// without depending on the character set.
void draw_handle(const Rectangle& rect, const Metrics& m) {
    float side = m.row;
    float thick = side * STYLE.bar_thick_frac;
    float gap = side * STYLE.bar_gap_frac;
    float bw = side * STYLE.bar_width_frac;
    float cx = rect.x + (side - bw) * 0.5f;
    float cy = rect.y + (rect.height - (3 * thick + 2 * gap)) * 0.5f;
    for (int i = 0; i < 3; ++i) {
        DrawRectangleRec({cx, cy + i * (thick + gap), bw, thick}, STYLE.text);
    }
}

void draw_text_at(const std::string& text, float x, const Rectangle& rect, const Metrics& m, Color color) {
    if (!engine_font_usable(ui_font()))
        return;
    Vector2 pos = {x, rect.y + (rect.height - m.font) * 0.5f};
    engine_draw_text(ui_font(), text.c_str(), pos, m.font, color);
}

} // namespace

static void draw_outline(Rectangle rect, float thick, Color color) {
    draw_round_rect_stroke(rect, STYLE.round * std::min(rect.width, rect.height) * 0.5f, thick, color, 8);
}

void ui_draw() {
    if (s_nodes.empty())
        return;
    ui_editing();   // ends an edit whose field is no longer on display, so it is not drawn as edited
    std::vector<int> rows = s_nodes[current_menu()].children;
    if (rows.empty() && s_nav.size() < 2) {
        // An empty interface: not even a handle, and above all no leftover clickable area, since the
        // hit test reads these rectangles.
        s_head_box = {0, 0, 0, 0};
        s_back_box = {0, 0, 0, 0};
        return;
    }
    Metrics m = metrics();
    layout(m, rows);
    Vector2 mouse = {input_mouse().x, input_mouse().y};
    draw_row(s_head_box, CheckCollisionPointRec(mouse, s_head_box));
    draw_handle(s_head_box, m);
    if (s_open && !s_nodes[current_menu()].label.empty()) {
        // The title of the menu on display only makes sense when open: closed, the stack is just the
        // handle.
        std::string title = s_nodes[current_menu()].label;
        draw_text_at(title, s_head_box.x + m.row, s_head_box, m, STYLE.text);
    }
    if (!s_open)
        return;
    if (s_nav.size() > 1) {
        draw_row(s_back_box, CheckCollisionPointRec(mouse, s_back_box));
        draw_text_at(back_label(), s_back_box.x + m.pad, s_back_box, m, STYLE.text);
    }
    for (int slot : rows) {
        // A getter run for an earlier row can have called ui.clear: a dead row has no target left, and
        // reading its reference would dereference nil (an engine crash, seen).
        if (!s_nodes[slot].alive)
            continue;
        // Local copies: reading a checkbox's state calls a script closure, which could declare a
        // widget and reallocate s_nodes under our feet.
        Rectangle rect = s_nodes[slot].box;
        Node::Kind kind = s_nodes[slot].kind;
        std::string label = s_nodes[slot].label;
        Value target = s_nodes[slot].target;
        bool checked = kind == Node::CHECKBOX && checkbox_state(target);
        draw_row(rect, CheckCollisionPointRec(mouse, rect));
        // A slider reserves the bottom of its row for the track, so the text is centred in what
        // remains.
        Rectangle text_rect = rect;
        if (kind == Node::SLIDER)
            text_rect.height = rect.height - m.track - m.pad;
        float tx = rect.x + m.pad;
        if (kind == Node::LIST_ITEM) {
            // A round mark for the selected item, like a radio button: single selection reads at a
            // glance, and the shape sets it apart from the square checkbox.
            Value item = s_nodes[slot].item;
            Value target = s_nodes[s_nodes[slot].parent].target;
            bool picked = same_item(item, ref_get(target));
            float r = m.box * 0.5f;
            Vector2 c = {rect.x + m.pad + r, rect.y + m.row * 0.5f};
            DrawCircleLinesV(c, r, STYLE.border);
            if (picked)
                DrawCircleV(c, r * (1.0f - STYLE.check_inset * 2.0f), STYLE.accent);
            tx = rect.x + m.pad + m.box + m.pad;
        }
        if (kind == Node::LIST) {
            std::string vtext = list_text(target);
            float vw = text_width(vtext, m.font);
            draw_text_at(vtext, rect.x + rect.width - m.pad - vw, rect, m, STYLE.text_dim);
        }
        if (kind == Node::TEXT_FIELD) {
            std::string placeholder = s_nodes[slot].placeholder;
            bool editing = slot == s_edit;
            std::string text = editing ? s_edit_text : text_field_value(target);
            // The text sits on the right, like a slider's value; a long one shows its end, where the cursor is.
            float cursor_w = m.font * STYLE.cursor_frac;
            float right_edge = rect.x + rect.width - m.pad - (editing ? cursor_w + m.pad * 0.25f : 0.0f);
            float avail = rect.width - 3.0f * m.pad - text_width(label, m.font) - (editing ? cursor_w : 0.0f);
            bool placeheld = text.empty() && !editing;
            std::string shown = placeheld ? placeholder : text;
            shown = text_edit_tail(shown, [&](const std::string& t) { return text_width(t, m.font) <= avail; });
            float vw = text_width(shown, m.font);
            draw_text_at(shown, right_edge - vw, rect, m, placeheld ? STYLE.text_dim : STYLE.text);
            if (editing) {
                draw_outline(rect, STYLE.border_thick * 2.0f, STYLE.accent);
                if (std::fmod(window_time() - s_edit_blink, 1.0) < 0.6) {
                    float ch = m.font * 1.1f;
                    DrawRectangleRec({right_edge + m.pad * 0.25f, rect.y + (rect.height - ch) * 0.5f, cursor_w, ch}, STYLE.text);
                }
            }
        }
        if (kind == Node::CHECKBOX) {
            // The label on the left, at the same abscissa as a button's, and the square on the
            // right, where a slider's value, a list's value and a sub-menu's chevron already sit:
            // one single reading order for the whole stack. Every square being the same size, their
            // left edges line up on their own, without a column having to be computed.
            Rectangle box = {rect.x + rect.width - m.pad - m.box, rect.y + (m.row - m.box) * 0.5f, m.box, m.box};
            draw_outline(box, STYLE.border_thick, STYLE.border);
            if (checked) {
                float inset = m.box * STYLE.check_inset;
                Rectangle fill = {box.x + inset, box.y + inset, m.box - 2 * inset, m.box - 2 * inset};
                DrawRectangleRounded(fill, STYLE.round, 6, STYLE.accent);
            }
        }
        if (kind == Node::SLIDER) {
            double vmin = s_nodes[slot].vmin;
            double vmax = s_nodes[slot].vmax;
            double value = slider_value(target, vmin, vmax, s_nodes[slot].vdefault);
            bool integral = s_nodes[slot].integral;
            Rectangle track = slider_track(rect, m);
            DrawRectangleRounded(track, 1.0f, 6, STYLE.track);
            float t = (float)((value - vmin) / (vmax - vmin));
            // A fill shorter than its own rounding would degenerate, so only the useful part is
            // drawn, and never less than the track's thickness.
            if (t > 0.0f) {
                float fw = track.width * t;
                if (fw < track.height)
                    fw = track.height;
                DrawRectangleRounded({track.x, track.y, fw, track.height}, 1.0f, 6, STYLE.accent);
            }
            std::string vtext = slider_text(value, integral);
            float vw = text_width(vtext, m.font);
            draw_text_at(vtext, rect.x + rect.width - m.pad - vw, text_rect, m, STYLE.text_dim);
        }
        draw_text_at(label, tx, text_rect, m, STYLE.text);
        if (kind == Node::MENU) {
            float cw = text_width(CHEVRON, m.font);
            draw_text_at(CHEVRON, rect.x + rect.width - m.pad - cw, rect, m, STYLE.text_dim);
        }
    }
}

namespace {

// The value denoted by the cursor's abscissa on a slider's track.
double slider_value_at(int slot, float mouse_x, const Metrics& m) {
    const Node& n = s_nodes[slot];
    Rectangle track = slider_track(n.box, m);
    float t = track.width > 0.0f ? (mouse_x - track.x) / track.width : 0.0f;
    if (t < 0.0f)
        t = 0.0f;
    if (t > 1.0f)
        t = 1.0f;
    return n.vmin + t * (n.vmax - n.vmin);
}

// Opens a list: its items are (RE)built here from the source as it stands now, so a source the program
// has modified shows up at the next opening, at no per-frame cost.
//
// The labels are computed BEFORE any allocation: value_to_string may call an instance's __str
// meta-method, hence Ollin code, which could declare a widget and reallocate s_nodes.
void open_list(int slot) {
    Value source = s_nodes[slot].source;
    uint32_t gen = s_nodes[slot].gen;
    auto items = ui_list_items(source);
    // Building the labels may have run Ollin code (the __str meta-method), hence ui.clear or
    // element.remove: the list may no longer exist.
    if (!node_alive(slot, gen))
        return;
    // The old items are removed: the source may have changed, and duplicates would pile up on every
    // opening.
    std::vector<int> old_items = s_nodes[slot].children;
    for (int child : old_items)
        free_subtree(child);
    s_nodes[slot].children.clear();
    for (const auto& it : items) {
        int item_slot = alloc_node(Node::LIST_ITEM, it.first, slot);
        s_nodes[item_slot].item = it.second;
    }
    s_nav.push_back(slot);
}

// A drag in progress: the value follows the cursor as long as the button is held, and the click stays
// consumed — otherwise releasing over the scene would make it react.
bool poll_drag() {
    if (s_drag < 0)
        return false;
    if (!node_alive(s_drag, s_drag_gen) || !input_mouse_down(Button::LEFT)) {
        s_drag = -1;
        return false;
    }
    int slot = s_drag;
    Metrics m = metrics();
    double wanted = slider_value_at(slot, input_mouse().x, m);
    Value target = s_nodes[slot].target;
    Value on_change = s_nodes[slot].on_change;
    bool integral = s_nodes[slot].integral;
    slider_set(target, on_change, integral ? (double)llround(wanted) : wanted, integral);
    return true;
}

} // namespace

bool ui_poll() {
    if (s_nodes.empty())
        return false;
    if (ui_editing() && keyboard_dismissed())
        commit_edit();   // the keyboard of a phone was closed by its user ("done"): the edit ends, validated
    if (poll_drag())
        return true;
    if (!input_mouse_pressed(Button::LEFT))
        return false;
    Vector2 p = {input_mouse().x, input_mouse().y};
    if (ui_editing()) {
        // A click on the field being edited goes on editing; anywhere else it validates. Either way it is consumed,
        // or ending an edit would also press whatever lies under the finger.
        if (!CheckCollisionPointRec(p, s_nodes[s_edit].box))
            commit_edit();
        return true;
    }
    // The rectangles come from the last frame drawn, so what one sees is what one clicks. Before the
    // first frame no row has a box, and therefore no click lands.
    if (CheckCollisionPointRec(p, s_head_box)) {
        s_open = !s_open;
        return true;
    }
    if (!s_open)
        return false;
    if (s_nav.size() > 1 && CheckCollisionPointRec(p, s_back_box)) {
        s_nav.pop_back();
        return true;
    }
    std::vector<int> rows = s_nodes[current_menu()].children;
    for (int slot : rows) {
        if (!CheckCollisionPointRec(p, s_nodes[slot].box))
            continue;
        // COPY before calling anything: the callback, or the reference's setter, can declare a widget
        // or call ui.clear and thus reallocate s_nodes. Passing a field by reference would leave a
        // dangling reference DURING the call.
        Node::Kind kind = s_nodes[slot].kind;
        Value action = s_nodes[slot].action;
        Value target = s_nodes[slot].target;
        Value on_change = s_nodes[slot].on_change;
        if (kind == Node::BUTTON) {
            if (action.is_callable())
                VM::current()->call_value(action);
        } else if (kind == Node::CHECKBOX) {
            toggle_checkbox(target, on_change);
        } else if (kind == Node::SLIDER) {
            // The click sets the value immediately, then the drag takes over until release.
            s_drag = slot;
            s_drag_gen = s_nodes[slot].gen;
            poll_drag();
        } else if (kind == Node::LIST) {
            open_list(slot);
        } else if (kind == Node::TEXT_FIELD) {
            begin_edit(slot);
        } else if (kind == Node::LIST_ITEM) {
            Value item = s_nodes[slot].item;
            int list_slot = s_nodes[slot].parent;
            Value list_target = s_nodes[list_slot].target;
            Value list_change = s_nodes[list_slot].on_change;
            s_nav.pop_back();      // choosing closes the list, as a drop-down does
            ref_set(list_target, item);
            if (list_change.is_callable())
                VM::current()->call_value(list_change, item);
        } else {
            s_nav.push_back(slot);
        }
        return true;   // the click is consumed, and must not reach mouse.pressed
    }
    return false;
}

bool ui_editing() {
    if (s_edit < 0)
        return false;
    if (!edit_on_display()) {
        end_edit();
        return false;
    }
    return true;
}

bool ui_wants_text() {
    return std::any_of(s_nodes.begin(), s_nodes.end(), [](const Node& n) { return n.alive && n.kind == Node::TEXT_FIELD; });
}

bool ui_edit_text(const std::string& text) {
    if (!ui_editing())
        return false;
    if (text_edit_append(s_edit_text, text, s_nodes[s_edit].max_chars))
        s_edit_blink = window_time();
    return true;
}

bool ui_edit_key(const std::string& name) {
    if (!ui_editing())
        return false;
    if (name == "return") {
        commit_edit();
    } else if (name == "escape") {
        end_edit();
    } else if (name == "backspace") {
        if (text_edit_erase_last(s_edit_text))
            s_edit_blink = window_time();
    }
    return true;
}

Value make_ui_module() {
    return MapBuilder()
        .fn("button", ui_button)
        .fn("checkbox", ui_checkbox)
        .fn("slider", ui_slider)
        .fn("list", ui_list)
        .fn("textField", ui_text_field)
        .fn("menu", ui_menu)
        .fn("show", ui_show)
        .fn("open", ui_open)
        .fn("close", ui_close)
        .fn("toggle", ui_toggle)
        .fn("back", ui_back)
        .fn("current", ui_current)
        .fn("clear", ui_clear)
        .done();
}
