// The `physics` module: the class World, and the bodies it makes. What a script reads and writes are the fields of a
// body (ball.x, ball.vy…): a step takes them, plays, and writes them back. The calculations are behind
// platform/physics.h.
#include "physics_module.h"
#include "module_utils.h"
#include "platform/physics.h"
#include <initializer_list>
#include <memory>

namespace {

constexpr double k_radian = 3.14159265358979323846 / 180.0;
constexpr double k_most_played = 0.25; // seconds in an update: a program that was held up does not catch up for ever

struct World {
    uint32_t gen = 0;
    Value self; // nil when the slot is unused
    std::unique_ptr<PhysicsWorld> physics;
    double time_step = 0.0;
    double left = 0.0;         // time not played yet, less than a step
    std::vector<Value> bodies; // by their number in `physics`; nil for none
    std::vector<int> free;
    std::vector<int> moved;
};
std::vector<World> s_worlds;

// Built once: the fields of every body are read and written at every step.
struct Keys {
    Value x{std::string("x")}, y{std::string("y")}, z{std::string("z")};
    Value vx{std::string("vx")}, vy{std::string("vy")}, vz{std::string("vz")};
    Value rx{std::string("rx")}, ry{std::string("ry")}, rz{std::string("rz")};
    Value grounded{std::string("grounded")}, resting{std::string("resting")};
    Value hit{std::string("hit")}, on{std::string("on")};
    Value id{std::string("id")};
};

const Keys& keys() {
    static const Keys k;
    return k;
}

Value world_class();
Value body_class();

World& world_of(const Value& self, const char* fn) {
    uint32_t gen;
    const int i = read_slot_handle(self, world_class(), fn, "a World", gen);
    if (i < 0 || i >= (int)s_worlds.size() || s_worlds[i].self.is_nil() || s_worlds[i].gen != gen)
        throw std::runtime_error(std::string(fn) + ": this world no longer exists");
    return s_worlds[i];
}

// The world of a body, and its number there.
World& world_of_body(const Value& body, const char* fn, int& id) {
    uint32_t gen;
    const int i = read_slot_handle(body, body_class(), fn, "a body", gen);
    const Value number = body.map_get(keys().id);
    if (i >= 0 && i < (int)s_worlds.size() && s_worlds[i].gen == gen && number.is_integer()) {
        World& w = s_worlds[i];
        const int64_t n = number.as_int();
        if (n >= 0 && n < (int64_t)w.bodies.size() && w.bodies[n].is_map() && w.bodies[n].mptr == body.mptr) {
            id = (int)n;
            return w;
        }
    }
    throw std::runtime_error(std::string(fn) + ": this body is not in a world any more");
}

void clear_world(World& w) {
    // Out of the table first: what they hold goes with them.
    const World gone = std::move(w);
    w = World{};
    w.gen = gone.gen + 1;
}

// A map of options. Only the names of the list are accepted, so that a misspelt one is an error and not a setting that
// silently does nothing.
class Options {
  public:
    Options(CallCtx& ctx, const char* fn, std::initializer_list<const char*> names) : fn_(fn) {
        if (ctx.argc < 2 || ctx.args[1].is_nil())
            return;
        if (!ctx.args[1].is_map())
            throw std::runtime_error(std::string(fn) + ": expected a map of options, got " + ctx.args[1].type_name());
        map_ = ctx.args[1];
        for (const auto& e : sorted_string_entries(map_, std::string(fn) + ": an option name")) {
            if (std::find(names.begin(), names.end(), e.first) != names.end())
                continue;
            std::string expected;
            for (const char* name : names)
                expected += (expected.empty() ? "" : ", ") + std::string(name);
            throw std::runtime_error(std::string(fn) + ": unknown option '" + e.first + "' (expected " + expected +
                                     ")");
        }
    }

    Value get(const char* name) const {
        return map_.is_map() ? map_.map_get(Value(std::string(name))) : Value{};
    }

    double num(const char* name, double absent) const {
        const Value v = get(name);
        if (v.is_nil())
            return absent;
        if (!v.is_number() || !std::isfinite(v.as_num()))
            refuse(name, "must be a number");
        return v.as_num();
    }

    double more_than_zero(const char* name, double absent) const {
        const double v = num(name, absent);
        if (!(v > 0.0))
            refuse(name, "must be more than 0");
        return v;
    }

    double zero_or_more(const char* name, double absent) const {
        const double v = num(name, absent);
        if (!get(name).is_nil() && !(v >= 0.0))
            refuse(name, "must be 0 or more");
        return v;
    }

    bool flag(const char* name) const {
        const Value v = get(name);
        return flag_arg(&v, 1, 0, fn_, false);
    }

    [[noreturn]] void refuse(const char* name, const char* rule) const {
        throw std::runtime_error(std::string(fn_) + ": " + name + " " + rule);
    }

  private:
    Value map_;
    const char* fn_;
};

Vec3d gravity_option(const Options& o) {
    const Value v = o.get("gravity");
    if (!v.is_array())
        return {0.0, -o.num("gravity", 9.81), 0.0};
    const std::vector<Value>& items = v.aptr->items;
    if (items.size() != 3 || !std::all_of(items.begin(), items.end(),
                                          [](const Value& i) { return i.is_number() && std::isfinite(i.as_num()); }))
        o.refuse("gravity", "must be a number (downwards) or an array of three");
    return {items[0].as_num(), items[1].as_num(), items[2].as_num()};
}

// World([options])
int world_init(CallCtx& ctx) {
    const Options o(ctx, "World", {"gravity", "bounceOver", "timeStep"});
    PhysicsSettings settings;
    settings.gravity = gravity_option(o);
    const Vec3d& g = settings.gravity;
    // More than what a step of fall gives, or what lies on a floor would bounce on it for ever.
    settings.bounce_over = o.zero_or_more("bounceOver", std::sqrt(g.x * g.x + g.y * g.y + g.z * g.z) / 20.0);
    const double time_step = o.more_than_zero("timeStep", 1.0 / 120.0);
    if (time_step > 0.1)
        o.refuse("timeStep", "must be at most 0.1");
    if (time_step < 0.0001)
        o.refuse("timeStep", "must be at least 0.0001");
    // A world that only this table still knows is one that no script can play any more: that is how they end.
    int slot = -1;
    for (size_t i = 0; i < s_worlds.size(); i++) {
        World& w = s_worlds[i];
        if (w.self.is_map() && w.self.mptr->refcount == 1)
            clear_world(w);
        if (slot < 0 && w.self.is_nil())
            slot = (int)i;
    }
    if (slot < 0) {
        slot = (int)s_worlds.size();
        s_worlds.emplace_back();
    }
    World& w = s_worlds[slot];
    w.self = ctx.args[0];
    w.physics = physics_world(settings);
    w.time_step = time_step;
    adopt_slot_handle(ctx.args[0], make_slot_handle(world_class(), slot, w.gen));
    return ctx.ret(Value{});
}

BodyKind kind_option(const Options& o, BodyKind absent) {
    const Value v = o.get("kind");
    if (v.is_nil())
        return absent;
    const std::string kind = v.is_string() ? v.as_string() : std::string();
    if (kind == "fixed")
        return BodyKind::FIXED;
    if (kind == "moved")
        return BodyKind::MOVED;
    if (kind != "free")
        o.refuse("kind", "must be \"fixed\", \"moved\" or \"free\"");
    if (absent != BodyKind::FREE)
        o.refuse("kind", "cannot be \"free\" for a box: it is \"fixed\" or \"moved\"");
    return BodyKind::FREE;
}

Vec3d vec_option(const Options& o, const char* x, const char* y, const char* z) {
    return {o.num(x, 0.0), o.num(y, 0.0), o.num(z, 0.0)};
}

void set_vec(Value& map, const Value& x, const Value& y, const Value& z, Vec3d v) {
    map.map_set(x, Value(v.x));
    map.map_set(y, Value(v.y));
    map.map_set(z, Value(v.z));
}

// What a sphere and a box have in common, then the body itself.
Value add_body(World& w, int slot, const Options& o, BodyAsked& asked) {
    asked.zone = o.flag("zone");
    if (asked.zone && asked.kind == BodyKind::FREE)
        o.refuse("zone", "is for a body that is fixed or moved");
    asked.place.at = vec_option(o, "x", "y", "z");
    asked.surface.bounce = o.zero_or_more("bounce", -1.0);
    asked.surface.drag = o.zero_or_more("drag", -1.0);
    asked.surface.friction = o.zero_or_more("friction", -1.0);
    if (asked.surface.bounce > 1.0)
        o.refuse("bounce", "must be from 0 to 1");

    Value body = make_slot_handle(body_class(), slot, w.gen);
    const Keys& k = keys();
    const int id = w.physics->add(asked);
    body.map_set(k.id, Value((int64_t)id));
    set_vec(body, k.x, k.y, k.z, asked.place.at);
    // Whatever carries a sphere has a speed, so that a script takes it away from the one of the sphere without asking.
    set_vec(body, k.vx, k.vy, k.vz, asked.speed);
    if (asked.kind == BodyKind::FREE) {
        body.map_set(k.grounded, Value::make_bool(false));
        body.map_set(k.resting, Value::make_bool(false));
        body.map_set(k.hit, Value(0.0));
        w.free.push_back(id);
    } else if (asked.kind == BodyKind::MOVED) {
        w.moved.push_back(id);
    }
    if (id >= (int)w.bodies.size())
        w.bodies.resize(id + 1);
    w.bodies[id] = body;
    return body;
}

int world_slot(const World& w) {
    return (int)(&w - s_worlds.data());
}

// world.addSphere(options)
int world_add_sphere(CallCtx& ctx) {
    World& w = world_of(ctx.args[0], "World.addSphere");
    const Options o(ctx, "World.addSphere",
                    {"x", "y", "z", "radius", "kind", "vx", "vy", "vz", "mass", "bounce", "drag", "friction", "zone"});
    BodyAsked asked;
    asked.kind = kind_option(o, BodyKind::FREE);
    asked.radius = o.more_than_zero("radius", 0.5);
    asked.mass = o.more_than_zero("mass", 1.0);
    asked.speed = vec_option(o, "vx", "vy", "vz");
    if (asked.kind != BodyKind::FREE && (asked.speed.x != 0.0 || asked.speed.y != 0.0 || asked.speed.z != 0.0))
        o.refuse("vx, vy, vz", "are for a free body");
    Value body = add_body(w, world_slot(w), o, asked);
    body.map_set(Value(std::string("radius")), Value(asked.radius));
    return ctx.ret(body);
}

// world.addBox(options)
int world_add_box(CallCtx& ctx) {
    World& w = world_of(ctx.args[0], "World.addBox");
    const Options o(ctx, "World.addBox",
                    {"x", "y", "z", "w", "h", "d", "kind", "rx", "ry", "rz", "slopeX", "slopeZ", "bounce", "drag",
                     "friction", "zone"});
    BodyAsked asked;
    asked.kind = kind_option(o, BodyKind::FIXED);
    asked.size = {o.more_than_zero("w", 1.0), o.more_than_zero("h", 1.0), o.more_than_zero("d", 1.0)};
    asked.slope_x = o.num("slopeX", 0.0);
    asked.slope_z = o.num("slopeZ", 0.0);
    if (std::fabs(asked.slope_x) * asked.size.x + std::fabs(asked.slope_z) * asked.size.z > 2.0 * asked.size.y)
        o.refuse("h", "must be enough for the slope: its lowest corner would be under the box");
    const Vec3d turned = vec_option(o, "rx", "ry", "rz");
    asked.place.turned = {turned.x * k_radian, turned.y * k_radian, turned.z * k_radian};
    Value body = add_body(w, world_slot(w), o, asked);
    MapBuilder(body).num("w", asked.size.x).num("h", asked.size.y).num("d", asked.size.z);
    const Keys& k = keys();
    set_vec(body, k.rx, k.ry, k.rz, turned);
    return ctx.ret(body);
}

double field(const Value& body, const Value& key, const char* fn) {
    const Value v = body.map_get(key);
    if (!v.is_number())
        throw std::runtime_error(std::string(fn) + ": the " + key.as_string() + " of a body must be a number, got " +
                                 v.type_name());
    return v.as_num();
}

Vec3d field_vec(const Value& body, const Value& x, const Value& y, const Value& z, const char* fn) {
    return {field(body, x, fn), field(body, y, fn), field(body, z, fn)};
}

void play(World& w, int steps, const char* fn) {
    const Keys& k = keys();
    for (int id : w.moved) {
        const Value& body = w.bodies[id];
        BodyPlace place{field_vec(body, k.x, k.y, k.z, fn), {}};
        if (!body.map_get(k.rx).is_nil()) { // a sphere has no angle
            const Vec3d turned = field_vec(body, k.rx, k.ry, k.rz, fn);
            place.turned = {turned.x * k_radian, turned.y * k_radian, turned.z * k_radian};
        }
        w.physics->move(id, place);
    }
    for (int id : w.free)
        w.physics->put(id, field_vec(w.bodies[id], k.x, k.y, k.z, fn), field_vec(w.bodies[id], k.vx, k.vy, k.vz, fn));
    w.physics->play(w.time_step, steps);
    for (int id : w.moved)
        set_vec(w.bodies[id], k.vx, k.vy, k.vz, w.physics->state(id).speed);
    for (int id : w.free) {
        Value& body = w.bodies[id];
        const BodyState& s = w.physics->state(id);
        set_vec(body, k.x, k.y, k.z, s.at);
        set_vec(body, k.vx, k.vy, k.vz, s.speed);
        body.map_set(k.grounded, Value::make_bool(s.grounded));
        body.map_set(k.resting, Value::make_bool(s.resting));
        body.map_set(k.hit, Value(s.hit));
        body.map_set(k.on, s.on < 0 ? Value{} : w.bodies[s.on]);
    }
}

// world.step(): one step.
int world_step(CallCtx& ctx) {
    World& w = world_of(ctx.args[0], "World.step");
    w.physics->forget_contacts();
    play(w, 1, "World.step");
    return ctx.ret(Value{});
}

// world.update(dt [, before]): the steps that fit in the time gone by, `before` being called before each one. What is
// left waits for the next update.
int world_update(CallCtx& ctx) {
    constexpr const char* FN = "World.update";
    const Value self = ctx.args[0];
    const double dt = num_arg(ctx.args, ctx.argc, 1, FN);
    const Value before = ctx.argc > 2 ? ctx.args[2] : Value{};
    if (!(dt >= 0.0))
        throw std::runtime_error(std::string(FN) + ": the time must be 0 or more");
    if (!before.is_nil() && !before.is_callable())
        throw std::runtime_error(std::string(FN) + ": expected a function, got " + before.type_name());
    World& w = world_of(self, FN);
    w.physics->forget_contacts();
    w.left += std::min(dt, k_most_played);
    // A hair less than a step is one: sixty pictures a second must give two steps each, and not one then three.
    const int steps = (int)std::floor(w.left / w.time_step + 1e-6);
    w.left = std::max(w.left - steps * w.time_step, 0.0);
    if (steps == 0) { // or the last hit would be told twice
        for (int id : w.free)
            w.bodies[id].map_set(keys().hit, Value(0.0));
    }
    if (before.is_nil()) {
        if (steps > 0)
            play(w, steps, FN);
        return ctx.ret(Value{});
    }
    for (int i = 0; i < steps; i++) {
        VM::current()->call_value(before);
        play(world_of(self, FN), 1, FN); // the function may have made another world, and moved the table
    }
    return ctx.ret(Value{});
}

// body.remove()
int body_remove(CallCtx& ctx) {
    int id;
    World& w = world_of_body(ctx.args[0], "Body.remove", id);
    w.physics->remove(id);
    for (std::vector<int>* list : {&w.free, &w.moved})
        list->erase(std::remove(list->begin(), list->end(), id), list->end());
    w.bodies[id] = Value{};
    return ctx.ret(Value{});
}

// ball.contacts(): what it touched during the last step or update, each body once, at its hardest.
int body_contacts(CallCtx& ctx) {
    int id;
    World& w = world_of_body(ctx.args[0], "Body.contacts", id);
    if (std::find(w.free.begin(), w.free.end(), id) == w.free.end())
        throw std::runtime_error("Body.contacts: only a free body has contacts");
    Value out = Value::make_array();
    for (const BodyContact& c : w.physics->contacts(id)) {
        out.array_push(MapBuilder()
                           .set("other", w.bodies[c.other])
                           .num("x", c.at.x)
                           .num("y", c.at.y)
                           .num("z", c.at.z)
                           .num("nx", c.normal.x)
                           .num("ny", c.normal.y)
                           .num("nz", c.normal.z)
                           .num("speed", c.speed)
                           .done());
    }
    return ctx.ret(out);
}

Value world_class() {
    static const Value cls = MapBuilder(Value::make_class("World"))
                                 .fn("init", world_init)
                                 .fn("addSphere", world_add_sphere)
                                 .fn("addBox", world_add_box)
                                 .fn("step", world_step)
                                 .fn("update", world_update)
                                 .done();
    return cls;
}

Value body_class() {
    static const Value cls =
        MapBuilder(Value::make_class("Body")).fn("remove", body_remove).fn("contacts", body_contacts).done();
    return cls;
}

} // namespace

void physics_reset() {
    s_worlds.clear();
}

Value make_physics_module() {
    return MapBuilder().set("World", world_class()).done();
}
