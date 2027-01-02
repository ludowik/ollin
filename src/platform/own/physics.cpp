// The physics of spheres among spheres and boxes. Each one is met by the point of it that is the nearest to the middle
// of the sphere: a floor pushes it up, a wall aside, and an edge lets it roll over. Nothing spins.
#include "platform/physics.h"
#include <algorithm>
#include <cmath>
#include <limits>

namespace {

constexpr double k_carries = 0.6; // a surface that looks up at least this much holds what is on it
constexpr double k_slow = 0.1;    // of its radius in a second: under this speed for k_rest_after seconds, a body rests
constexpr double k_rest_after = 0.5;
constexpr double k_half_turn = 3.14159265358979323846;
constexpr int k_most_pieces = 64; // of a step: beyond, a body is so fast that it may go through a wall

struct Bounds {
    Vec3d low;
    Vec3d high;

    bool meets(const Bounds& o) const {
        return low.x <= o.high.x && o.low.x <= high.x && low.y <= o.high.y && o.low.y <= high.y && low.z <= o.high.z &&
               o.low.z <= high.z;
    }
};

Bounds around(Vec3d at, Vec3d half) {
    return {at - half, at + half};
}

Bounds around_both(const Bounds& a, const Bounds& b) {
    return {{std::min(a.low.x, b.low.x), std::min(a.low.y, b.low.y), std::min(a.low.z, b.low.z)},
            {std::max(a.high.x, b.high.x), std::max(a.high.y, b.high.y), std::max(a.high.z, b.high.z)}};
}

// A place ready for use: where the three axes of the body point.
struct Pose {
    Vec3d at;
    Vec3d x{1, 0, 0};
    Vec3d y{0, 1, 0};
    Vec3d z{0, 0, 1};

    Vec3d inside(Vec3d p) const {
        const Vec3d d = p - at;
        return {dot(d, x), dot(d, y), dot(d, z)};
    }
    Vec3d turned(Vec3d v) const {
        return x * v.x + y * v.y + z * v.z;
    }
    Vec3d outside(Vec3d p) const {
        return at + turned(p);
    }
};

Pose pose_of(const BodyPlace& place) {
    const Vec3d& t = place.turned;
    if (t == Vec3d{})
        return {place.at};
    const double cx = std::cos(t.x), sx = std::sin(t.x);
    const double cy = std::cos(t.y), sy = std::sin(t.y);
    const double cz = std::cos(t.z), sz = std::sin(t.z);
    return {place.at,
            {cz * cy, sz * cy, -sy},
            {cz * sy * sx - sz * cx, sz * sy * sx + cz * cx, cy * sx},
            {cz * sy * cx + sz * sx, sz * sy * cx - cz * sx, cy * cx}};
}

// The nearest point of a body, and the way out of it.
struct Nearest {
    Vec3d at;
    Vec3d normal;
    double gap; // under 0 inside
    bool face;  // not an edge nor a corner
};

struct Body {
    bool alive = true;
    BodyAsked asked;
    BodyPlace target; // of a moved one
    Pose pose;
    Pose before;   // a piece of a step earlier
    Bounds bounds; // of its pose, for what is not free
    bool moving = false;
    // The rest is for the free ones.
    BodyState state;
    Vec3d drift;  // the speed that what carries it gave it, which it keeps in the air
    Vec3d normal; // of what carries it
    Vec3d was;    // a piece of a step earlier
    bool flying = false; // nothing carried it a piece of a step earlier
    double slow_for = 0.0;
    std::vector<BodyContact> contacts;

    bool ball() const {
        return asked.radius > 0.0;
    }
    double slow() const {
        return asked.radius * k_slow;
    }
};

Nearest nearest_of_ball(const Body& b, Vec3d p) {
    const Vec3d d = p - b.pose.at;
    const double far = length(d);
    const Vec3d normal = far > 0.0 ? d * (1.0 / far) : Vec3d{0, 1, 0};
    return {b.pose.at + normal * b.asked.radius, normal, far - b.asked.radius, true};
}

// Of a slanted top, the point that is the nearest to one above it: under it, or on the edges beyond which it falls.
// `face` is for the first.
Vec3d nearest_of_top(const Body& b, Vec3d p, Vec3d up, bool& face) {
    const Vec3d half = b.asked.size * 0.5;
    const double sx = b.asked.slope_x;
    const double sz = b.asked.slope_z;
    const auto top = [&](double x, double z) { return Vec3d{x, half.y + sx * x + sz * z, z}; };
    const Vec3d under = p - up * ((p.y - top(p.x, p.z).y) * up.y);
    const double x = std::clamp(under.x, -half.x, half.x);
    const double z = std::clamp(under.z, -half.z, half.z);
    face = x == under.x && z == under.z;
    if (face)
        return under;
    Vec3d best;
    double least = std::numeric_limits<double>::infinity();
    const auto keep = [&](Vec3d q) {
        const double far = length(p - q);
        if (far < least) {
            least = far;
            best = q;
        }
    };
    if (x != under.x)
        keep(top(x, std::clamp((p.z + sz * (p.y - top(x, 0.0).y)) / (1.0 + sz * sz), -half.z, half.z)));
    if (z != under.z)
        keep(top(std::clamp((p.x + sx * (p.y - top(0.0, z).y)) / (1.0 + sx * sx), -half.x, half.x), z));
    return best;
}

Nearest nearest_of_box(const Body& b, Vec3d point) {
    const Vec3d half = b.asked.size * 0.5;
    const double sx = b.asked.slope_x;
    const double sz = b.asked.slope_z;
    const Vec3d p = b.pose.inside(point);
    Vec3d q{std::clamp(p.x, -half.x, half.x), 0.0, std::clamp(p.z, -half.z, half.z)};
    const double top = half.y + sx * q.x + sz * q.z;
    q.y = std::clamp(p.y, -half.y, top);
    const double flat = 1.0 / std::sqrt(1.0 + sx * sx + sz * sz);
    const Vec3d up = Vec3d{-sx, 1.0, -sz} * flat;
    Vec3d normal;
    double gap;
    bool face = true;
    if (p.y > top) {
        q = nearest_of_top(b, p, up, face);
        const Vec3d d = p - q;
        gap = length(d);
        normal = face ? up : d * (1.0 / gap);
    } else if (q == p) { // its middle is inside: out by the shortest way
        const double ways[] = {(p.y - top) * flat, -half.y - p.y, p.x - half.x,
                               -half.x - p.x,      p.z - half.z,  -half.z - p.z};
        const Vec3d normals[] = {up, {0, -1, 0}, {1, 0, 0}, {-1, 0, 0}, {0, 0, 1}, {0, 0, -1}};
        const int way = (int)(std::max_element(ways, ways + 6) - ways);
        gap = ways[way];
        normal = normals[way];
        q = p - normal * gap;
    } else {
        const Vec3d d = p - q;
        gap = length(d);
        normal = d * (1.0 / gap);
        face = (d.x != 0.0) + (d.y != 0.0) + (d.z != 0.0) == 1;
    }
    return {b.pose.outside(q), b.pose.turned(normal), gap, face};
}

Nearest nearest_of(const Body& b, Vec3d p) {
    return b.ball() ? nearest_of_ball(b, p) : nearest_of_box(b, p);
}

Bounds bounds_of(const Body& b) {
    if (b.ball())
        return around(b.pose.at, {b.asked.radius, b.asked.radius, b.asked.radius});
    Vec3d half = b.asked.size * 0.5;
    half.y += std::fabs(b.asked.slope_x) * half.x + std::fabs(b.asked.slope_z) * half.z;
    const auto reach = [&](double x, double y, double z) {
        return std::fabs(x) * half.x + std::fabs(y) * half.y + std::fabs(z) * half.z;
    };
    return around(b.pose.at, {reach(b.pose.x.x, b.pose.y.x, b.pose.z.x), reach(b.pose.x.y, b.pose.y.y, b.pose.z.y),
                              reach(b.pose.x.z, b.pose.y.z, b.pose.z.z)});
}

// The fixed bodies, in boxes that hold boxes, so that a free one only looks at those around it.
class FixedTree {
  public:
    void build(const std::vector<Body>& bodies) {
        nodes_.clear();
        items_.clear();
        for (size_t i = 0; i < bodies.size(); i++) {
            if (bodies[i].alive && bodies[i].asked.kind == BodyKind::FIXED)
                items_.push_back({(int)i, bodies[i].bounds});
        }
        if (!items_.empty())
            split(0, (int)items_.size());
    }

    void find(const Bounds& around, std::vector<int>& found) const {
        // A node comes before what it holds: what does not meet it is passed over whole.
        size_t i = 0;
        while (i < nodes_.size()) {
            const Node& n = nodes_[i];
            if (!n.bounds.meets(around)) {
                i = (size_t)n.next;
                continue;
            }
            for (int k = n.first; k < n.first + n.count; k++) {
                if (items_[k].bounds.meets(around))
                    found.push_back(items_[k].body);
            }
            i++;
        }
    }

  private:
    struct Item {
        int body;
        Bounds bounds;
    };
    struct Node {
        Bounds bounds;
        int first;
        int count; // 0 when it holds other nodes
        int next;  // the node after all those that it holds
    };

    void split(int first, int last) {
        const size_t self = nodes_.size();
        Bounds all = items_[first].bounds;
        Bounds middles = around(middle(items_[first]), {});
        for (int i = first + 1; i < last; i++) {
            all = around_both(all, items_[i].bounds);
            middles = around_both(middles, around(middle(items_[i]), {}));
        }
        const bool leaf = last - first <= 4;
        nodes_.push_back({all, first, leaf ? last - first : 0, 0});
        if (!leaf) {
            const Vec3d wide = middles.high - middles.low;
            double Vec3d::*axis = wide.x >= wide.y && wide.x >= wide.z ? &Vec3d::x
                                  : wide.y >= wide.z                   ? &Vec3d::y
                                                                       : &Vec3d::z;
            const int half = (first + last) / 2;
            std::nth_element(items_.begin() + first, items_.begin() + half, items_.begin() + last,
                             [axis](const Item& a, const Item& b) { return middle(a).*axis < middle(b).*axis; });
            split(first, half);
            split(half, last);
        }
        nodes_[self].next = (int)nodes_.size();
    }

    static Vec3d middle(const Item& i) {
        return (i.bounds.low + i.bounds.high) * 0.5;
    }

    std::vector<Item> items_;
    std::vector<Node> nodes_;
};

class OwnWorld final : public PhysicsWorld {
  public:
    explicit OwnWorld(const PhysicsSettings& settings)
        : gravity_(settings.gravity), asked_bounce_over_(settings.bounce_over) {
        const double strength = length(gravity_);
        if (strength > 0.0)
            up_ = gravity_ * (-1.0 / strength);
    }

    int add(const BodyAsked& asked) override {
        Body b;
        b.asked = asked;
        b.target = asked.place;
        b.pose = pose_of(asked.place);
        b.bounds = bounds_of(b);
        b.state.at = asked.place.at;
        b.state.speed = asked.speed;
        int id = (int)bodies_.size();
        if (unused_.empty()) {
            bodies_.push_back(std::move(b));
        } else {
            id = unused_.back();
            unused_.pop_back();
            bodies_[id] = std::move(b);
        }
        if (asked.kind != BodyKind::FIXED)
            (asked.kind == BodyKind::FREE ? free_ : moved_).push_back(id);
        changed();
        return id;
    }

    void remove(int body) override {
        bodies_[body] = Body{};
        bodies_[body].alive = false;
        unused_.push_back(body);
        for (std::vector<int>* list : {&free_, &moved_})
            list->erase(std::remove(list->begin(), list->end(), body), list->end());
        for (int id : free_) {
            Body& b = bodies_[id];
            b.contacts.erase(std::remove_if(b.contacts.begin(), b.contacts.end(),
                                            [body](const BodyContact& c) { return c.other == body; }),
                             b.contacts.end());
        }
        changed();
    }

    void move(int body, const BodyPlace& place) override {
        bodies_[body].target = place;
    }

    void put(int body, Vec3d at, Vec3d speed) override {
        Body& b = bodies_[body];
        if (b.state.at == at && b.state.speed == speed)
            return;
        // Stopped by hand, whole or along an axis: of what carried it, nothing is left there either.
        const bool stopped = speed == Vec3d{};
        for (double Vec3d::*axis : {&Vec3d::x, &Vec3d::y, &Vec3d::z}) {
            if (stopped || (speed.*axis == 0.0 && b.state.speed.*axis != 0.0))
                b.drift.*axis = 0.0;
        }
        b.state.at = at;
        b.state.speed = speed;
        disturb(b);
    }

    void play(double dt, int steps) override {
        if (stale_) {
            fixed_.build(bodies_);
            stale_ = false;
        }
        // More than what a step of fall gives, or what lies on a floor would bounce on it for ever.
        bounce_over_ = asked_bounce_over_ < 0.0 ? length(gravity_) * std::max(0.05, 1.5 * dt) : asked_bounce_over_;
        for (int id : moved_) {
            Body& b = bodies_[id];
            const BodyPlace& from = b.asked.place;
            // By the shortest way: an angle that goes from 359 to 0 did not go round.
            for (double Vec3d::*axis : {&Vec3d::x, &Vec3d::y, &Vec3d::z}) {
                const double by = b.target.turned.*axis - b.asked.place.turned.*axis;
                if (std::fabs(by) > k_half_turn)
                    b.asked.place.turned.*axis = b.target.turned.*axis - std::remainder(by, 2.0 * k_half_turn);
            }
            b.moving = !(from.at == b.target.at && from.turned == b.target.turned);
            b.state.speed = (b.target.at - from.at) * (1.0 / (dt * steps));
        }
        for (int step = 0; step < steps; step++) {
            const int pieces = pieces_of(dt);
            for (int piece = 0; piece < pieces; piece++) {
                place_moved((step + (piece + 1.0) / pieces) / steps);
                play_piece(dt / pieces);
            }
        }
        for (int id : moved_)
            bodies_[id].asked.place = bodies_[id].target;
    }

    void forget_contacts() override {
        for (int id : free_) {
            Body& b = bodies_[id];
            b.state.hit = 0.0;
            // One that rests is not looked at again, and still touches what it did; but not what it no longer touched
            // when it stopped. The zones that move are told as they come.
            b.contacts.erase(std::remove_if(b.contacts.begin(), b.contacts.end(),
                                            [&](const BodyContact& c) {
                                                const Body& other = bodies_[c.other];
                                                return !b.state.resting || !touches(b, other) ||
                                                       (other.asked.zone && other.asked.kind == BodyKind::MOVED);
                                            }),
                             b.contacts.end());
        }
    }

    const BodyState& state(int body) const override {
        return bodies_[body].state;
    }

    const std::vector<BodyContact>& contacts(int body) const override {
        return bodies_[body].contacts;
    }

  private:
    static void wake(Body& b) {
        b.state.resting = false;
        b.slow_for = 0.0;
    }

    // What one that rested still touched is to be seen again.
    static void disturb(Body& b) {
        if (b.state.resting)
            b.contacts.clear();
        wake(b);
    }

    // What stood on a body that is gone, or is where one comes, must be looked at again.
    void changed() {
        stale_ = true;
        for (int id : free_)
            wake(bodies_[id]);
    }

    // A step is played in several pieces when a body would go by more than half its radius, or it could go through a
    // wall.
    int pieces_of(double dt) const {
        double most = 1.0;
        for (int id : free_)
            most = std::max(most, 2.0 * length(bodies_[id].state.speed) * dt / bodies_[id].asked.radius);
        return (int)std::ceil(std::min(most, (double)k_most_pieces));
    }

    void place_moved(double part) {
        for (int id : moved_) {
            Body& b = bodies_[id];
            const BodyPlace& from = b.asked.place;
            b.before = b.pose;
            if (!b.moving)
                continue;
            b.pose = part >= 1.0 ? pose_of(b.target)
                                 : pose_of({from.at + (b.target.at - from.at) * part,
                                            from.turned + (b.target.turned - from.turned) * part});
            b.bounds = bounds_of(b);
        }
    }

    void play_piece(double dt) {
        for (int id : free_) {
            Body& b = bodies_[id];
            if (b.state.resting) {
                if (!disturbed(b)) {
                    meet_moved_zones(b, dt);
                    continue;
                }
                disturb(b);
            }
            b.was = b.state.at;
            b.state.speed = b.state.speed + gravity_ * dt;
            b.state.at = b.state.at + b.state.speed * dt;
            b.flying = b.state.on < 0;
            b.state.grounded = false;
            b.state.on = -1;
            meet_all(b, dt);
        }
        meet_each_other(dt);
        for (int id : free_) {
            Body& b = bodies_[id];
            if (b.state.resting)
                continue;
            roll(b, dt);
            rest(b, dt);
        }
    }

    Bounds reach_of(const Body& b) const {
        const double r = b.asked.radius * 1.1; // it may be pushed towards another one
        return around(b.state.at, {r, r, r});
    }

    // A hair further than a meeting: one that it only stands on as well.
    static bool touches(const Body& b, const Body& other) {
        if (other.asked.kind == BodyKind::FREE)
            return length(other.state.at - b.state.at) < (other.asked.radius + b.asked.radius) * 1.01;
        return nearest_of(other, b.state.at).gap < b.asked.radius * 1.01;
    }

    // Is one that rests met by something that moves, or did something that it touched go away? That may have held it.
    bool disturbed(const Body& b) const {
        const Bounds reach = reach_of(b);
        return std::any_of(moved_.begin(), moved_.end(),
                           [&](int id) {
                               const Body& other = bodies_[id];
                               return other.moving && !other.asked.zone && other.bounds.meets(reach) &&
                                      touches(b, other);
                           }) ||
               std::any_of(b.contacts.begin(), b.contacts.end(), [&](const BodyContact& c) {
                   const Body& other = bodies_[c.other];
                   if (other.asked.kind == BodyKind::FREE)
                       return !other.state.resting && !touches(b, other);
                   return other.moving && !other.asked.zone;
               });
    }

    void meet_zone(Body& b, int id, double dt) {
        const Body& zone = bodies_[id];
        const Nearest n = nearest_of(zone, b.state.at);
        if (n.gap < b.asked.radius)
            note(b, {id, n.at, n.normal, length(b.state.speed - speed_at(zone, n.at, dt))});
    }

    // One that rests is let through by the zones that come, and goes on resting.
    void meet_moved_zones(Body& b, double dt) {
        const Bounds reach = reach_of(b);
        for (int id : moved_) {
            if (bodies_[id].asked.zone && bodies_[id].bounds.meets(reach))
                meet_zone(b, id, dt);
        }
    }

    void meet_all(Body& b, double dt) {
        near_.clear();
        const Bounds reach = reach_of(b);
        fixed_.find(reach, near_);
        for (int id : moved_) {
            if (bodies_[id].bounds.meets(reach))
                near_.push_back(id);
        }
        // The faces first: put back on the face of one box, a sphere no longer touches the edges of the boxes beside
        // it, which would stop it at every joint of a floor.
        for (const bool faces : {true, false}) {
            for (int id : near_) {
                const Body& other = bodies_[id];
                if (other.asked.zone)
                    continue;
                const Nearest n = nearest_of(other, b.state.at);
                if (n.gap < b.asked.radius && (n.face || !faces))
                    meet(b, id, n, dt);
            }
        }
        for (int id : near_) {
            if (bodies_[id].asked.zone)
                meet_zone(b, id, dt);
        }
    }

    static double said(double by_surface, double by_body) {
        return std::max(by_surface >= 0.0 ? by_surface : by_body, 0.0);
    }

    // Of what it carries at `p`. What its last move would do to `p` once more, and not what it did to come there: a
    // ball on what turns would drift outwards.
    static Vec3d speed_at(const Body& body, Vec3d p, double dt) {
        if (body.asked.kind != BodyKind::MOVED)
            return {};
        return (body.pose.outside(body.before.inside(p)) - p) * (1.0 / dt);
    }

    void meet(Body& b, int id, const Nearest& n, double dt) {
        const Body& other = bodies_[id];
        Vec3d surface = speed_at(other, n.at, dt);
        b.state.at = b.state.at + n.normal * (b.asked.radius - n.gap);
        if (dot(n.normal, up_) > k_carries) {
            b.state.grounded = true;
            b.state.on = id; // the last one met is the highest: it is met although the others raised the sphere
            b.normal = n.normal;
            // What carries it takes it along: only its own speed counts, and how the surface rises.
            surface = surface - level(surface) + b.drift;
        }
        const double into = -dot(b.state.speed - surface, n.normal);
        if (into > 0.0) {
            b.state.speed =
                b.state.speed +
                n.normal * (into * (1.0 + bounce(into, said(other.asked.surface.bounce, b.asked.surface.bounce))));
            b.state.hit = std::max(b.state.hit, into);
            if (b.flying && b.state.on != id) // a wall met in the air takes this speed too
                b.drift = b.drift - n.normal * std::min(dot(b.drift, n.normal), 0.0);
        }
        note(b, {id, n.at, n.normal, std::max(into, 0.0)});
    }

    double bounce(double into, double part) const {
        return into > bounce_over_ ? part : 0.0;
    }

    // Without what goes up or down.
    Vec3d level(Vec3d v) const {
        return v - up_ * dot(v, up_);
    }

    static void note(Body& b, const BodyContact& contact) {
        for (BodyContact& c : b.contacts) {
            if (c.other == contact.other) {
                if (contact.speed >= c.speed)
                    c = contact;
                return;
            }
        }
        b.contacts.push_back(contact);
    }

    // The free bodies between them. In order along x, each one only looks at those that begin before its end.
    void meet_each_other(double dt) {
        const auto begins = [this](int id) {
            const double x = bodies_[id].state.at.x - bodies_[id].asked.radius;
            return std::isnan(x) ? -std::numeric_limits<double>::infinity() : x; // or there would be no order
        };
        std::sort(free_.begin(), free_.end(), [&](int a, int b) {
            const double x = begins(a);
            const double y = begins(b);
            return x != y ? x < y : a < b;
        });
        for (size_t i = 0; i < free_.size(); i++) {
            Body& a = bodies_[free_[i]];
            const double end = a.state.at.x + a.asked.radius;
            for (size_t j = i + 1; j < free_.size() && begins(free_[j]) < end; j++)
                meet_pair(free_[i], free_[j], dt);
        }
    }

    void meet_pair(int first, int second, double dt) {
        Body& a = bodies_[first];
        Body& b = bodies_[second];
        const Vec3d d = b.state.at - a.state.at;
        const double reach = a.asked.radius + b.asked.radius;
        const double square = dot(d, d);
        if (!(square < reach * reach) || (a.state.resting && b.state.resting))
            return;
        const double far = std::sqrt(square);
        const Vec3d normal = far > 0.0 ? d * (1.0 / far) : Vec3d{0, 1, 0};
        const double into = dot(a.state.speed - b.state.speed, normal);
        // Leaning on one that rests, or lying on it, does not wake it, or two of them would never stop.
        const double weighs = std::fabs(dot(gravity_, normal)) * dt * (a.asked.mass + b.asked.mass);
        for (Body* body : {&a, &b}) {
            if (into - weighs / body->asked.mass > body->slow())
                wake(*body);
        }
        // One that still rests holds like a wall: nothing would stop it if it was pushed into the floor.
        const double light_a = a.state.resting ? 0.0 : 1.0 / a.asked.mass;
        const double light_b = b.state.resting ? 0.0 : 1.0 / b.asked.mass;
        const double light = light_a + light_b;
        const Vec3d out = normal * ((reach - far) / light);
        a.state.at = a.state.at - out * light_a;
        b.state.at = b.state.at + out * light_b;
        if (into > 0.0) {
            const double part = bounce(into, std::max({a.asked.surface.bounce, b.asked.surface.bounce, 0.0}));
            const Vec3d push = normal * (into * (1.0 + part) / light);
            a.state.speed = a.state.speed - push * light_a;
            b.state.speed = b.state.speed + push * light_b;
            a.state.hit = std::max(a.state.hit, into);
            b.state.hit = std::max(b.state.hit, into);
        }
        const Vec3d at = a.state.at + normal * a.asked.radius;
        note(a, {second, at, normal * -1.0, std::max(into, 0.0)});
        note(b, {first, at, normal, std::max(into, 0.0)});
        const double rises = dot(normal, up_);
        a.state.grounded = a.state.grounded || -rises > k_carries;
        b.state.grounded = b.state.grounded || rises > k_carries;
    }

    // Takes the speed of what carries it, and loses some of its own on it.
    void roll(Body& b, double dt) {
        if (b.state.on < 0)
            return;
        const Body& other = bodies_[b.state.on];
        const Vec3d carried = level(speed_at(other, b.state.at - b.normal * b.asked.radius, dt));
        b.state.speed = b.state.speed + carried - b.drift;
        b.drift = carried;
        const Vec3d own = b.state.speed - carried;
        const Vec3d along = own - b.normal * dot(own, b.normal);
        const double speed = length(along);
        if (speed == 0.0)
            return;
        const Surface& surface = other.asked.surface;
        const double drag = said(surface.drag, b.asked.surface.drag);
        const double friction = said(surface.friction, b.asked.surface.friction);
        const double left =
            speed * std::max(1.0 - drag * dt, 0.0) + std::min(friction * dot(gravity_, b.normal) * dt, 0.0);
        b.state.speed = b.state.speed - along * (1.0 - std::max(left, 0.0) / speed);
    }

    void rest(Body& b, double dt) {
        const bool held = b.state.on >= 0 && !bodies_[b.state.on].moving;
        // By the way it went, and not by its speed: between two slopes, each one sends back what the other one just
        // did.
        if (!held || !(length(b.state.at - b.was) < b.slow() * dt)) {
            b.slow_for = 0.0;
            return;
        }
        b.slow_for += dt;
        if (b.slow_for >= k_rest_after) {
            b.state.resting = true;
            b.state.speed = {};
        }
    }

    Vec3d gravity_;
    Vec3d up_; // null without gravity: nothing then carries anything
    double asked_bounce_over_;
    double bounce_over_ = 0.0;
    std::vector<Body> bodies_;
    std::vector<int> unused_;
    std::vector<int> free_;
    std::vector<int> moved_;
    std::vector<int> near_;
    FixedTree fixed_;
    bool stale_ = false;
};

} // namespace

std::unique_ptr<PhysicsWorld> physics_world(const PhysicsSettings& settings) {
    return std::make_unique<OwnWorld>(settings);
}
