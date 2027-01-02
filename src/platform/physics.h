#pragma once
// Bodies that move, fall and meet. Nothing here says how it is worked out: own/physics.cpp is the engine's own way, and
// another one only has to answer PhysicsWorld. In double: a ball that slows down goes by less than a float can add.
#include <cmath>
#include <memory>
#include <vector>

struct Vec3d {
    double x = 0.0;
    double y = 0.0;
    double z = 0.0;
};

inline Vec3d operator+(Vec3d a, Vec3d b) {
    return {a.x + b.x, a.y + b.y, a.z + b.z};
}

inline Vec3d operator-(Vec3d a, Vec3d b) {
    return {a.x - b.x, a.y - b.y, a.z - b.z};
}

inline Vec3d operator*(Vec3d v, double k) {
    return {v.x * k, v.y * k, v.z * k};
}

inline bool operator==(Vec3d a, Vec3d b) {
    return a.x == b.x && a.y == b.y && a.z == b.z;
}

inline double dot(Vec3d a, Vec3d b) {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}

inline double length(Vec3d v) {
    return std::sqrt(dot(v, v));
}

enum class BodyKind {
    FIXED,
    MOVED, // where the program says: what it meets is pushed, and it never is
    FREE   // moved by the world
};

// What a surface does to what touches it. Under 0, the surface does not say, and what touches it does.
struct Surface {
    double bounce = -1.0;   // the part of the speed a hit sends back
    double drag =
        -1.0; // the speed lost in a second of rolling, as a part of what is left: it never quite stops anything
    double friction = -1.0; // the steepest slope that holds what is on it; on the flat, it ends in a stop
};

struct BodyPlace {
    Vec3d at;     // the middle
    Vec3d turned; // in radians, about x, then y, then z
};

struct BodyAsked {
    BodyKind kind = BodyKind::FIXED;
    bool zone = false;    // tells what is in it, and lets it through
    double radius = 0.0;  // of a sphere; 0 for a box
    Vec3d size;           // of a box
    double slope_x = 0.0; // how much the top of the box rises along its x and its z: the middle keeps its height
    double slope_z = 0.0;
    BodyPlace place;
    Vec3d speed; // of a free one
    double mass = 1.0;
    Surface surface;
};

// A body, as the world left it. All but its speed is for a free one: where another one is, it was told.
struct BodyState {
    Vec3d at;
    Vec3d speed;
    double hit = 0.0;      // the speed of its hardest meeting
    int on = -1;           // the body that carries it, fixed or moved
    bool grounded = false; // something holds it up
    bool resting = false;  // it stopped, and waits for something to happen to it
};

struct BodyContact {
    int other;
    Vec3d at;
    Vec3d normal; // from the other one
    double speed; // how fast they met
};

struct PhysicsSettings {
    Vec3d gravity;
    double bounce_over =
        -1.0; // a slower meeting does not bounce, or nothing would ever be still; under 0, the world chooses
};

class PhysicsWorld {
  public:
    virtual ~PhysicsWorld() = default;

    // A body is known by the number that `add` gives, which may be given again once it is removed. A box cannot be
    // free.
    virtual int add(const BodyAsked& asked) = 0;
    virtual void remove(int body) = 0;

    // Where a moved body will be at the end of the next `play`, which takes it there evenly, and turns it by the
    // shortest way.
    virtual void move(int body, const BodyPlace& place) = 0;
    // For a free body. Saying again what it already is changes nothing: it does not wake one that rests. A speed
    // brought to 0, whole or along an axis, is a stop: what carried it gave it none either.
    virtual void put(int body, Vec3d at, Vec3d speed) = 0;

    // Plays `steps` steps of `dt` seconds. What was met, and how hard, adds up until forget_contacts.
    virtual void play(double dt, int steps) = 0;
    virtual void forget_contacts() = 0;

    virtual const BodyState& state(int body) const = 0;
    virtual const std::vector<BodyContact>& contacts(int body) const = 0; // of a free body, each other one once
};

std::unique_ptr<PhysicsWorld> physics_world(const PhysicsSettings& settings);
