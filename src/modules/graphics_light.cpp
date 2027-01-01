// The Light class, and what the surfaces do with it: the ambient, the highlight and the relief.
#include "graphics3d_internal.h"
#include "module_utils.h"
#include <stdexcept>
#include <string>

// A colour as the r/g/b/a fields (0..1) of a map — how a Light instance carries its colour.
static void set_color_fields(Value& map, Rgba c) {
    map.map_set(Value(std::string("r")), Value(c.r / 255.0));
    map.map_set(Value(std::string("g")), Value(c.g / 255.0));
    map.map_set(Value(std::string("b")), Value(c.b / 255.0));
    map.map_set(Value(std::string("a")), Value(c.a / 255.0));
}

// The type is 0 for a directional light and 1 for a point one; x, y and z are its direction or its place.
static void set_place(Value& light, int type, double x, double y, double z) {
    light.map_set(Value(std::string("type")), Value((int64_t)type));
    light.map_set(Value(std::string("dx")), Value(x));
    light.map_set(Value(std::string("dy")), Value(y));
    light.map_set(Value(std::string("dz")), Value(z));
}

void reset3d_settings() {
    gfx_lighting = Lighting{};
    gfx_atlas = Tiles{};
}

// gfx.ambient(v | colour): ambient light, which turns the lit mode on.
static int gfx_ambient(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (is_color_arg(args, argc, 0)) {
        color_to_floats(gfx_to_color(args[0]), gfx_lighting.ambient);
        gfx_lighting.ambient[3] = 1.0f;
    } else {
        float v = argc > 0 ? (float)num_arg(args, argc, 0, "gfx.ambient") : 0.15f;
        gfx_lighting.ambient[0] = v;
        gfx_lighting.ambient[1] = v;
        gfx_lighting.ambient[2] = v;
        gfx_lighting.ambient[3] = 1.0f;
    }
    gfx_lighting.used = true;
    return ctx.ret(Value{});
}

// gfx.specular([strength [, shininess]]): the highlight a light leaves on every lit surface. The
// default is a soft, wide one; a strength of 0 leaves the diffuse light alone, and a larger shininess
// narrows the spot. With no argument the defaults come back.
static int gfx_specular(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    const Lighting unset;
    double strength = argc > 0 ? num_arg(args, argc, 0, "gfx.specular") : unset.specular[0];
    double shininess = argc > 1 ? num_arg(args, argc, 1, "gfx.specular") : unset.specular[1];
    // Written as the negation of the valid range, so that NaN (which compares false to everything) is refused too.
    if (!(strength >= 0.0)) {
        throw std::runtime_error("gfx.specular: the strength must be 0 or more");
    }
    if (!(shininess >= 1.0)) {
        throw std::runtime_error("gfx.specular: the shininess must be at least 1");
    }
    gfx_lighting.specular[0] = (float)strength;
    gfx_lighting.specular[1] = (float)shininess;
    return ctx.ret(Value{});
}

// gfx.shadows([reach]): the solids throw shadows under a directional light, and show those of the others up to `reach` from
// the camera; 0 for none. The same number of texels covers that distance, so the further it is, the coarser they are.
static int gfx_shadows(CallCtx& ctx) {
    const double reach = ctx.argc > 0 ? num_arg(ctx.args, ctx.argc, 0, "gfx.shadows") : 30.0;
    if (!(reach >= 0.0 && reach <= 1e6))
        throw std::runtime_error("gfx.shadows: the reach must be from 0 to 1000000");
    gfx_lighting.shadows = (float)reach;
    return ctx.ret(Value{});
}

// gfx.bump([height [, grain]]): relief for the textured surfaces of the 3D block (one setting for the
// whole block, like the light), read from the texture itself — the brighter a texel, the higher it stands, and the light then shades the slopes. Both
// numbers are heights in scene units: how high a white texel stands above a black one, and how high the
// grain is. The grain is fine noise that only shows where a texel is bigger than a screen pixel, to give
// a surface seen close more to look at than the texture holds. Without argument, or with 0, the surface is flat.
static int gfx_bump(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    double height = argc > 0 ? num_arg(args, argc, 0, "gfx.bump") : 0.0;
    double grain = argc > 1 ? num_arg(args, argc, 1, "gfx.bump") : 0.0;
    if (!(height >= 0.0)) {
        throw std::runtime_error("gfx.bump: the height must be 0 or more");
    }
    if (!(grain >= 0.0)) {
        throw std::runtime_error("gfx.bump: the grain must be 0 or more");
    }
    gfx_lighting.bump[0] = (float)height;
    gfx_lighting.bump[1] = (float)grain;
    return ctx.ret(Value{});
}

// Light class (native, like Camera and Color).
// Phase 1: a single active light, directional or point. A Light object carries its own
// configuration (type, direction or position, colour, enabled) and, on every mutation,
// pushes it into the global lighting state (last written wins).

static void refuse_null_direction(double x, double y, double z) {
    if (is_null_direction(x, y, z))
        throw std::runtime_error("gfx.light: a directional light needs a direction, and (0, 0, 0) is none");
}

static void apply_light_from_instance(const Value& self) {
    int type = (int)map_number_or(self, "type", 0);
    float x = (float)map_number_or(self, "dx", 0.0);
    float y = (float)map_number_or(self, "dy", -1.0);
    float z = (float)map_number_or(self, "dz", 0.0);
    // A directional light with a NULL direction is refused: the shader would compute
    // normalize(vec3(0)), which is undefined — measured as "the light contributes nothing" on one
    // driver, but nothing guarantees that elsewhere. A meaningless argument is refused, never
    // silently ignored. A point light has no such case: its position is a place, not a direction.
    if (type == 0)
        refuse_null_direction(x, y, z);
    gfx_lighting.type = type;
    if (type == 1) {
        gfx_lighting.position = Vec3{x, y, z};
        gfx_lighting.target = Vec3{0.0f, 0.0f, 0.0f};
    } else {
        gfx_lighting.position = Vec3{0.0f, 0.0f, 0.0f};
        gfx_lighting.target = Vec3{x, y, z};
    }
    gfx_lighting.color[0] = (float)map_number_or(self, "r", 1.0);
    gfx_lighting.color[1] = (float)map_number_or(self, "g", 1.0);
    gfx_lighting.color[2] = (float)map_number_or(self, "b", 1.0);
    gfx_lighting.color[3] = (float)map_number_or(self, "a", 1.0);
    gfx_lighting.on = holds(self.map_get(Value(std::string("enabled"))));
    gfx_lighting.used = true;
}

// light.setDir(x,y,z): aims a directional light (direction of propagation).
static int light_set_dir(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Value self = args[0];
    double dx = num_arg(args, argc, 1, "Light.setDir");
    double dy = num_arg(args, argc, 2, "Light.setDir");
    double dz = num_arg(args, argc, 3, "Light.setDir");
    refuse_null_direction(dx, dy, dz);   // before any write: a refused call leaves the light as it was
    set_place(self, 0, dx, dy, dz);
    apply_light_from_instance(self);
    return ctx.ret(self);
}

static int light_set_pos(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Value self = args[0];
    // One at a time, in order: an error names the first wrong one, which the order of the arguments of a call would not.
    double x = num_arg(args, argc, 1, "Light.setPos");
    double y = num_arg(args, argc, 2, "Light.setPos");
    double z = num_arg(args, argc, 3, "Light.setPos");
    set_place(self, 1, x, y, z);
    apply_light_from_instance(self);
    return ctx.ret(self);
}

// light.setColor(colour): the light's colour.
static int light_set_color(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Value self = args[0];
    if (is_color_arg(args, argc, 1)) {
        set_color_fields(self, gfx_to_color(args[1]));
    }
    apply_light_from_instance(self);
    return ctx.ret(self);
}

// light.enable(bool): turns the light on or off (on by default).
static int light_enable(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Value self = args[0];
    bool on = flag_arg(args, argc, 1, "Light.enable", true);
    self.map_set(Value(std::string("enabled")), Value::make_bool(on));
    apply_light_from_instance(self);
    return ctx.ret(self);
}

// Fills a Light instance from ("dir"|"point", x,y,z [, colour]) and enables it: what gfx.light and the Light
// constructor share, `who` naming the caller in an error. For "dir", (x,y,z) is the direction of propagation; for
// "point", the position.
static void light_fill(Value& inst, Value* args, int argc, const char* who) {
    const std::string name(who);
    // The kind is an IDENTIFIER: anything else used to become "dir" in silence, so a mistyped call
    // lit the scene the wrong way with no word said.
    if (argc > 0 && !args[0].is_string())
        throw std::runtime_error(name + ": expected \"dir\" or \"point\"");
    std::string type = argc > 0 ? args[0].as_string() : "dir";
    if (type != "dir" && type != "point")
        throw std::runtime_error(name + ": unknown kind '" + type + "' — expected \"dir\" or \"point\"");
    const Vec3 at = vec3_arg(args, argc, 1, who);
    Rgba c = color_arg_or_white(args, argc, 4);
    set_place(inst, type == "point" ? 1 : 0, at.x, at.y, at.z);
    set_color_fields(inst, c);
    inst.map_set(Value(std::string("enabled")), Value::make_bool(true));
    apply_light_from_instance(inst);
}

// Light(kind, x,y,z [, colour]): the constructor, the same as gfx.light.
static int light_init(CallCtx& ctx) {
    light_fill(ctx.args[0], ctx.args + 1, ctx.argc - 1, "Light");
    return ctx.ret(Value{});
}

static Value make_light_class() {
    return MapBuilder(Value::make_class("Light"))
        .fn("init", light_init)
        .fn("setDir", light_set_dir)
        .fn("setPos", light_set_pos)
        .fn("setColor", light_set_color)
        .fn("enable", light_enable)
        .done();
}

Value light_class() {
    static Value cls = make_light_class();
    return cls;
}

// gfx.light("dir"|"point", x,y,z [, colour]): creates a Light object and enables it.
static int gfx_light(CallCtx& ctx) {
    Value inst = Value::make_map();
    inst.set_class(light_class());
    light_fill(inst, ctx.args, ctx.argc, "gfx.light");
    return ctx.ret(inst);
}

void register_light(Value& m) {
    m.map_set(Value(std::string("ambient")), Value::make_builtin(gfx_ambient));
    m.map_set(Value(std::string("specular")), Value::make_builtin(gfx_specular));
    m.map_set(Value(std::string("bump")), Value::make_builtin(gfx_bump));
    m.map_set(Value(std::string("shadows")), Value::make_builtin(gfx_shadows));
    m.map_set(Value(std::string("light")), Value::make_builtin(gfx_light));
}
