#include "value.h"
#include <deque>

std::size_t ValueHash::other(const Value& v) noexcept {
    switch (v.tag) {
    case Value::T_NIL:
        return 0;
    case Value::T_INTEGER:
        return std::hash<int64_t>{}(v.as_int());
    case Value::T_FLOAT: {
        double d = v.as_float();
        // A float holding an integral value must hash like the equal INTEGER, to stay consistent
        // with ValueEqual. double_fits_int64 guards the cast: without it a float key outside the
        // int64 range (m[1e300]) would be UB, and would trap on WASM.
        if (double_fits_int64(d)) {
            int64_t i = static_cast<int64_t>(d);
            if (static_cast<double>(i) == d)
                return std::hash<int64_t>{}(i);
        }
        return std::hash<double>{}(d);
    }
    case Value::T_MAP:
        return std::hash<void*>{}((void*)v.mptr);
    case Value::T_ARRAY:
        return std::hash<void*>{}((void*)v.aptr);
    case Value::T_ITERATOR:
        return std::hash<void*>{}((void*)v.iptr);
    case Value::T_FUNCTION:
        return std::hash<int64_t>{}(v.ival);
    case Value::T_BUILTIN:
        return std::hash<int64_t>{}(v.ival);
    case Value::T_BOOL:
        // The boolean is a type of its own: `true` is NOT the key `1`. The hash therefore keeps it
        // apart from the integer, unlike the INTEGER/FLOAT pair, which is deliberately merged.
        return std::hash<int64_t>{}(v.ival) ^ 0x9e3779b9u;
    case Value::T_CLOSURE:
        return std::hash<void*>{}((void*)v.cptr);
    case Value::T_CLASS:
        return std::hash<void*>{}((void*)v.mptr);
    case Value::T_RANGE:
        return std::hash<void*>{}((void*)v.rptr);
    case Value::T_COROUTINE:
        return std::hash<void*>{}((void*)v.coptr);
    default:
        return 0;
    }
}

bool ValueEqual::other(const Value& a, const Value& b) noexcept {
    if (a.tag == b.tag) {
        switch (a.tag) {
        case Value::T_NIL:
            return true;
        case Value::T_INTEGER:
            return a.as_int() == b.as_int();
        case Value::T_FLOAT:
            return a.as_float() == b.as_float();
        case Value::T_MAP:
            return a.mptr == b.mptr;
        case Value::T_ARRAY:
            return a.aptr == b.aptr;
        case Value::T_ITERATOR:
            return a.iptr == b.iptr;
        case Value::T_FUNCTION:
            return a.ival == b.ival;
        case Value::T_BUILTIN:
            return a.ival == b.ival;
        case Value::T_BOOL:
            return a.as_bool() == b.as_bool();
        case Value::T_CLOSURE:
            return a.cptr == b.cptr;
        case Value::T_CLASS:
            return a.mptr == b.mptr;
        case Value::T_RANGE:
            return a.rptr == b.rptr;
        case Value::T_COROUTINE:
            return a.coptr == b.coptr;
        default:
            return false;
        }
    }
    // Cross-type numeric equality: INTEGER(1) == FLOAT(1.0).
    if (a.is_number() && b.is_number())
        return a.as_num() == b.as_num();
    return false;
}

Value Map::get(const Value& k) const {
    const Value* v = find_ptr(k);
    return v ? *v : Value{};
}

const Value* Map::find_ptr(const Value& k) const {
    if (shape) {
        if (!k.is_string())
            return nullptr;
        int i = shape->slot_of(k.sptr);
        return i < 0 ? nullptr : &slots[i];
    }
    auto it = dict.find(k);
    if (it == dict.end())
        return nullptr;
    return &it->second;
}

uint64_t g_map_epoch = 0;

// Past these, an instance goes back to a dictionary: slot_of is a linear search, and every distinct order of field names
// is a shape that lives for ever, so a script adding computed field names to its objects must not grow the table without
// end. The cap is per CLASS, not per process: the playground runs program after program in one engine.
static constexpr size_t k_max_shape_fields = 32;
static constexpr size_t k_max_class_shapes = 4096;

void Map::take_root_shape() {
    if (shape || !dict.empty() || !proto.is_class())
        return;
    Map* cls = proto.mptr;
    if (!cls->root_shape) {
        Shape* root = new Shape();   // never freed: see Shape
        root->root = root;
        cls->root_shape = root;
    }
    shape = cls->root_shape;
}

void Map::leave_shape() {
    for_each([&](const Value& k, const Value& v) { set_dict(k, v); });
    slots.clear();
    shape = nullptr;
}

void Map::clear_for_script() {
    if (dict.size() > MapPool::POOL_MAX_SIZE)
        decltype(dict){}.swap(dict);   // a big map gives its buckets back: the pool would keep them pinned
    clear_entries();
    take_root_shape();
    mark_rebuilt();
}

void Map::copy_from(const Map& from) {
    dict = from.dict;   // one allocation at the right size, where Map::set would rehash as it grows
    slots = from.slots;
    shape = from.shape;
    proto = from.proto;   // the shape implies this class, so it is copied with it and not given through set_class
    mark_rebuilt();
}

// The shape that follows `from` when the field `k` is added, or nullptr when none may be made.
static const Shape* shape_after(const Shape* from, const Value& k) {
    auto it = from->next.find(k.sptr);
    if (it != from->next.end())
        return it->second;
    if (from->keys.size() >= k_max_shape_fields || from->root->tree_size >= k_max_class_shapes)
        return nullptr;
    ++from->root->tree_size;
    Shape* to = new Shape();   // never freed: see Shape
    to->keys = from->keys;
    to->keys.push_back(k);
    to->names = from->names;
    to->names.push_back(k.sptr);
    to->root = from->root;
    from->next.emplace(k.sptr, to);
    return to;
}

// The write to a shaped instance; false once the map has left its shape, for set_dict to finish. Out of line, like every
// path that is not set_dict's own (see there).
[[gnu::noinline]] bool Map::set_shaped(const Value& k, const Value& v) {
    version = ++g_map_epoch;
    if (k.is_string() && !v.is_nil()) {
        int i = shape->slot_of(k.sptr);
        if (i >= 0) {
            slots[i] = v;
            return true;
        }
        if (const Shape* to = shape_after(shape, k)) {
            slots.push_back(v);
            shape = to;
            layout = version;
            return true;
        }
    } else if (v.is_nil() && !find_ptr(k)) {
        return true;   // removing an absent field changes nothing
    }
    leave_shape();
    layout = version;
    return false;
}

// ⚠ The ONLY caller of robin_hood's insertion: a second one (dict.emplace in leave_shape) made GCC stop inlining it here,
// and so did the shaped path written inside this function (+1.4 % on the map benchmark, measured).
void Map::set_dict(const Value& k, const Value& v) {
    // A nil value REMOVES the key, matching Lua's `t[k] = nil` — a read can never tell "never set"
    // from "set to nil" apart anyway (m.k reads nil either way), so keeping a ghost entry only
    // made len() overcount and a `for k, v in m` walk visit a key the script meant to drop.
    // `layout` moves when an entry appears or disappears, which is what can move or invalidate the slot a
    // GET_INDEX cache points at; overwriting a value in place leaves the slot where it is, so a cached read
    // still lands on it and sees the new value. `version` moves on every write, for the readers of the content.
    version = ++g_map_epoch;
    if (v.is_nil()) {
        if (dict.erase(k) != 0)
            layout = version;
    } else if (dict.insert_or_assign(k, v).second) {
        layout = version;
    }
}

void Map::drop_proto() {
    proto = Value();
}

// A deque, never a vector: class_name_text hands out references, which a vector would leave dangling when it grows.
static std::deque<std::string> s_class_names(1);   // ids start at 1: 0 is "no name"
static robin_hood::unordered_map<std::string, uint16_t> s_class_ids;

uint16_t class_name_id(const std::string& name) {
    auto it = s_class_ids.find(name);
    if (it != s_class_ids.end())
        return it->second;
    if (s_class_names.size() > std::numeric_limits<uint16_t>::max())
        throw std::runtime_error("too many different class names (max 65535)");
    uint16_t id = (uint16_t)s_class_names.size();
    s_class_names.push_back(name);
    s_class_ids.emplace(name, id);
    return id;
}

const std::string& class_name_text(uint16_t id) {
    return s_class_names[id];
}
