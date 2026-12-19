#pragma once
// Included by chunk.h after Value is defined; do not include directly.
#include "fixed_pool.h"
#include "robin_hood.h"

// Nearly every key is a string, so that case is answered inline and the rest goes out of line.
struct ValueHash {
    std::size_t operator()(const Value& v) const noexcept {
        if (v.tag == Value::T_STRING)
            return v.str_hash;
        return other(v);
    }
    static std::size_t other(const Value& v) noexcept;
};

struct ValueEqual {
    bool operator()(const Value& a, const Value& b) const noexcept {
        if (a.tag == Value::T_STRING) // strings are interned: equal means the same object
            return b.tag == Value::T_STRING && a.sptr == b.sptr;
        return other(a, b);
    }
    static bool other(const Value& a, const Value& b) noexcept;
};

// Monotonic global epoch: every map mutation gets a unique version. The GET_INDEX inline cache
// (vm.cpp) relies on it — a (Map*, version) pair identifies one state of one map, and stays
// unambiguous when an address is reused by the pool.
extern uint64_t g_map_epoch;

// The SHAPE of an instance (a hidden class): the names of its fields, in the order they were added. Every instance of a
// class starts from the class's root shape and moves along shared transitions as fields appear, so instances that got
// the same fields in the same order share one shape, and a field is the same SLOT in all of them. That is what lets the
// GET_INDEX cache hold (shape, slot) instead of (object, address): one entry serves every instance, where the per-object
// entry missed on each new object (measured: 137 instructions for a field read across objects, against 65 on one).
// A shape implies its class (the root belongs to one class), and shapes are never freed, so a pointer to one is never
// reused: a cache entry can only ever name the shape it saw.
struct Shape {
    std::vector<Value> keys;                 // string Values, slot order: they keep the names alive
    std::vector<const InternedStr*> names;   // the same, packed: what slot_of scans
    // The transitions are a cache of the shapes made from this one, filled through a const Shape*.
    mutable robin_hood::unordered_flat_map<const InternedStr*, const Shape*> next;
    Shape* root;          // the class's root shape, which counts the shapes of its tree
    mutable size_t tree_size = 1;
    int slot_of(const InternedStr* k) const {
        for (size_t i = 0; i < names.size(); ++i)
            if (names[i] == k)
                return (int)i;
        return -1;
    }
};

struct Map {
  private:
    // An instance with a shape keeps its fields in `slots` (slots[i] is shape->keys[i], never nil) and `dict` is empty;
    // any other map — and an instance that left its shape — keeps them in `dict`. `dict` is private so that nothing
    // walks it and misses the fields of an instance: get/find_ptr/set, for_each and size answer for both stores.
    robin_hood::unordered_map<Value, Value, ValueHash, ValueEqual> dict;

  public:
    const Shape* shape = nullptr;   // read by the GET_INDEX cache, written only by Map
    std::vector<Value> slots;
    int refcount = 1;
    // The map's role. It fits in the alignment hole before userdata, so sizeof(Map) is unchanged.
    // ENUM is tested ONLY on writes (SET_INDEX): an enum reads like an ordinary map — iterable,
    // len, print — but refuses every mutation.
    // MODULE marks the root object of a built-in module (math, string, gfx…), set once by
    // make_builtin_module. It is read in exactly two places: Value::type_name (typeof(math) says
    // "module", not "map") and CALL_METHOD's self-injection (see the comment there). It is NOT a
    // separate Value tag — a module is still is_map() everywhere else (proto_chain_get, the
    // ref-counted release/retain switch, SET_INDEX…), which is the whole point: a distinct TAG
    // was tried before (T_MODULE, removed 2026-07-20) and required every one of those places to
    // grow a matching branch, and still broke on a value HELD BY a module — a Color instance
    // nested in a module kept losing its own identity across three fix attempts before the tag
    // was scrapped. MODULE lives only on the module's own root Map, never propagates to whatever
    // the module contains, and so needs no such branch anywhere else.
    // ⚠ Never set on a value the enum path can also mark: a class instance's own map is PLAIN,
    // a class object itself is T_CLASS (a different tag, unaffected by kind at all).
    enum Kind : uint8_t { PLAIN = 0, ENUM = 1, MODULE = 2 };
    Kind kind = PLAIN;
    // The NAME of a class, as an id of the registry below (0 for a map that is no class). It sits in the alignment
    // hole after `kind`, so sizeof(Map) is unchanged, and it is not reset on recycling: only a class reads it, and
    // Value::make_class always sets it.
    uint16_t class_name = 0;
    void* userdata = nullptr;
    // The next map of the lookup chain, which is a SLOT of the map and not an entry of `dict`, on purpose: an entry
    // could be written with any value by any script or JSON text, and the engine, which follows it as a pointer to a
    // map, would crash on a number — or loop for ever on a cycle. For an INSTANCE it is its class; for a CLASS, the
    // class it extends. Only the engine fills it (Value::set_class: instantiating a class, a native module building
    // its objects; Value::make_class: `extends`), so it is nil or a class BY CONSTRUCTION, with no cycle (a parent
    // exists before its child), and no reader checks. A script can neither read nor write it: `__class__` and
    // `__parent__` are keys like any others, held in `dict`. nil for a map that is neither.
    Value proto;
    uint64_t version = 0;   // = ++g_map_epoch on every mutation; 0 means never mutated
    // = ++g_map_epoch when an entry appears or disappears (and on recycling), NOT when a value is overwritten in
    // place: that is what moves or invalidates a slot, and so the only thing a GET_INDEX cache holding a pointer
    // to a value has to watch. `version` still tells a reader of the CONTENT (the camera cache) that something
    // changed.
    uint64_t layout = 0;
    // For a CLASS, the shape its instances start from (made on the first instance). Reset when the class is recycled,
    // so a new class at the same address never inherits it.
    const Shape* root_shape = nullptr;

    size_t size() const {
        return shape ? slots.size() : dict.size();
    }
    template <class F> void for_each(F&& f) const {
        if (shape) {
            for (size_t i = 0; i < slots.size(); ++i)
                f(shape->keys[i], slots[i]);
        } else {
            for (auto& kv : dict)
                f(kv.first, kv.second);
        }
    }
    // Empties both stores and drops the shape, without touching the class, the kind or the counters. Inline: MapPool::release
    // calls it, and release is inlined all over run_goto.
    void clear_entries() {
        dict.clear();   // this can re-enter the pool through nested releases (see FixedPool)
        slots.clear();
        shape = nullptr;
    }
    // map.clear: also gives the buckets of a big map back, and an instance its class's root shape.
    void clear_for_script();
    // Gives a class instance its class's root shape. Only an EMPTY map takes one, so a native object that sets fields
    // before its class (MapBuilder::set before klass) keeps a dictionary: correct, only slower to read.
    void take_root_shape();
    // Moves the fields into `dict` and drops the shape: a nil write, a non-string key, too many fields.
    void leave_shape();
    // Copies the entries of another map and its class (map.copy).
    void copy_from(const Map& from);

    // Marks the map as changed in layout and content at once, for a bulk rewrite (copy, clear). MapPool::release keeps
    // its own inline spelling: it is inlined all over run_goto, whose code layout is measured.
    void mark_rebuilt() {
        version = layout = ++g_map_epoch;
    }

    Value get(const Value& k) const;
    // Location of the value, or nullptr when absent. This is what lets the GET_INDEX inline
    // cache keep a NON-owning reference: the map itself keeps the value alive as long as its
    // version does not change. Only dereference after validating (Map*, layout).
    const Value* find_ptr(const Value& k) const;
    void set(const Value& k, const Value& v) {
        if (shape && set_shaped(k, v))
            return;
        set_dict(k, v);
    }
    bool set_shaped(const Value& k, const Value& v);
    void set_dict(const Value& k, const Value& v);
    // Out of line: release() is inlined wherever a Value lets go of a map, which is everywhere in run_goto.
    [[gnu::noinline]] void drop_proto();
};

// The names of the classes. A class is named when it is made (the declaration, or the native module that builds it),
// and the name is what a printed instance wears: `{Dog}`. The registry holds each distinct name once.
uint16_t class_name_id(const std::string& name);
const std::string& class_name_text(uint16_t id);

struct MapPool {
    static constexpr int CAP = 64;
    FixedPool<Map, CAP> pool;

    Map* acquire() {
        if (Map* m = pool.take()) {
            m->refcount = 1;
            m->userdata = nullptr;
            return m;   // kind and version were already reset by release()
        }
        return new Map();
    }
    // clear() does not free robin_hood's buckets, so only small maps are pooled: a large
    // transient map would otherwise stay pinned in this static pool and its memory never
    // returned. Same reasoning as ArrayPool and ArrayIteratorPool.
    static constexpr size_t POOL_MAX_SIZE = 1024;
    void release(Map* m) {
        if (m->size() > POOL_MAX_SIZE) {
            delete m; // a big map: ~Map frees the entries and the buckets, and it is never pooled
            return;
        }
        if (!m->proto.is_nil())
            m->drop_proto();   // before the capacity test, like the data: letting go of a class can re-enter the pool
        m->clear_entries();
        m->root_shape = nullptr;
        m->version = m->layout = ++g_map_epoch;  // recycling: invalidates every inline cache aimed at this Map*
        m->kind = Map::PLAIN;             // otherwise a recycled map would come back frozen (enum) or as a module
        pool.store_or_delete(m);
    }
};
// A namespace-scope inline variable, not a function-local static: the latter carries a
// thread-safe initialization guard checked on EVERY call, measured to bloat a hot accessor's
// code and slow it down when inlined into a path used regardless of whether pooling is ever
// exercised (see the same fix and its measurement on closure_pool()/upvalue_pool(), CLAUDE.md).
inline MapPool s_map_pool;
inline MapPool& map_pool() {
    return s_map_pool;
}
