// Array pseudo-methods: arr.len(), arr.push(v), arr.map(fn) and so on.
//
// They are built ONCE at startup into a map, like the `string` module, so that GET_INDEX resolves
// `arr.<m>` with a plain lookup (see VM::array_module_) instead of a chain of string comparisons
// rebuilding a closure on every access.
//
// The array is the FIRST argument: CALL_METHOD injects the receiver as self for an array, so
// `arr.push(v)` arrives here as (arr, v).
#include "array_module.h"
#include "module_utils.h"
#include "random_module.h"
#include "../vm.h"
#include <algorithm>
#include <exception>
#include <stdexcept>

// Uniform message convention: "array.<method>: expected (array, <params>)". The name keeps the
// `array.` prefix because it is the same native function whatever the call form.
static void arr_check(const CallCtx& ctx, int min_argc, const char* sig) {
    if (ctx.argc < min_argc || !ctx.args[0].is_array())
        throw std::runtime_error(std::string("array.") + sig);
}

static int arr_len(CallCtx& ctx) {
    arr_check(ctx, 1, "len: expected (array)");
    return ctx.ret(Value((int64_t)ctx.args[0].array_size()));
}

static int arr_push(CallCtx& ctx) {
    arr_check(ctx, 1, "push: expected (array, value)");
    if (ctx.argc >= 2)
        ctx.args[0].array_push(ctx.args[1]);
    return ctx.ret(ctx.args[0]);
}

static int arr_pop(CallCtx& ctx) {
    arr_check(ctx, 1, "pop: expected (array)");
    return ctx.ret(ctx.args[0].array_pop());
}

static int arr_dequeue(CallCtx& ctx) {
    arr_check(ctx, 1, "dequeue: expected (array)");
    return ctx.ret(ctx.args[0].array_shift());
}

// insert(i, v): positional insertion, 1-based. Appending is push, so a lone value is refused.
static int arr_insert(CallCtx& ctx) {
    arr_check(ctx, 1, "insert: expected (array, index, value)");
    if (ctx.argc < 3 || !ctx.args[1].is_integer())
        throw std::runtime_error("insert: expected (array, index, value); use push to append");
    ctx.args[0].array_insert(ctx.args[1].as_int(), ctx.args[2]);
    return ctx.ret(ctx.args[0]);
}

static int arr_delete(CallCtx& ctx) {
    arr_check(ctx, 1, "delete: expected (array, index)");
    if (ctx.argc >= 2 && ctx.args[1].is_integer())
        return ctx.ret(ctx.args[0].array_remove(ctx.args[1].as_int()));
    return ctx.ret(Value{});
}

// 0-based index of the array's first element identical to v — ValueEqual, the same rule as a map
// key (pointer identity for maps, arrays, instances, closures and ranges; value equality for
// numbers, strings and booleans), NEVER a script's __eq — or -1 when none matches. Shared by
// indexOf, has and remove, the only difference between them being what they do with it.
static int64_t arr_find(const std::vector<Value>& items, const Value& v) {
    for (size_t i = 0; i < items.size(); i++) {
        if (ValueEqual{}(items[i], v))
            return (int64_t)i;
    }
    return -1;
}

static int arr_index_of(CallCtx& ctx) {
    arr_check(ctx, 2, "indexOf: expected (array, value)");
    int64_t i = arr_find(ctx.args[0].aptr->items, ctx.args[1]);
    return ctx.ret(i < 0 ? Value{} : Value(i + 1)); // 1-based, like every other array index
}

static int arr_has(CallCtx& ctx) {
    arr_check(ctx, 2, "has: expected (array, value)");
    return ctx.ret(Value::make_bool(arr_find(ctx.args[0].aptr->items, ctx.args[1]) >= 0));
}

// remove(v): removes the array's first element identical to v (see arr_find) and returns it, or
// nil when none matched.
//
// This is `delete` reached from the other end: `delete(i)` needs an index, and inside a
// `for i, x in arr` loop that index is a position in the loop's frozen snapshot (ArrayIterator
// copies the array once at MAKE_ITER) — it drifts past the live array's bounds as earlier
// removals shrink it (`bubbles.delete(i)` for several dead bubbles in the same loop throws
// "array index out of bounds"). Removing by reference has no such drift: `bubbles.remove(bubble)`
// finds the object wherever it currently sits in the live array, however many prior removals
// happened this same loop.
static int arr_remove(CallCtx& ctx) {
    arr_check(ctx, 2, "remove: expected (array, value)");
    auto& items = ctx.args[0].aptr->items;
    int64_t i = arr_find(items, ctx.args[1]);
    if (i < 0)
        return ctx.ret(Value{});
    Value removed = std::move(items[(size_t)i]);
    items.erase(items.begin() + (ptrdiff_t)i);
    return ctx.ret(removed);
}

// A SHALLOW copy: a new array holding the same elements, the nil ones included. What the elements
// hold (a map, an array, an instance) is shared, as anywhere else in the language.
static int arr_copy(CallCtx& ctx) {
    arr_check(ctx, 1, "copy: expected (array)");
    Value result = Value::make_array();
    result.aptr->items = ctx.args[0].aptr->items;
    return ctx.ret(result);
}

static int arr_reverse(CallCtx& ctx) {
    arr_check(ctx, 1, "reverse: expected (array)");
    std::vector<Value>& items = ctx.args[0].aptr->items;
    std::reverse(items.begin(), items.end());
    return ctx.ret(ctx.args[0]);
}

// It draws from the Random given, which keeps its own sequence, or else from the engine's generator: `math.seed` makes
// a shuffle repeatable.
static int arr_shuffle(CallCtx& ctx) {
    arr_check(ctx, 1, "shuffle: expected (array[, random])");
    std::vector<Value>& items = ctx.args[0].aptr->items;
    if (ctx.argc >= 2) {
        RandomScope scope(ctx.args[1], "array.shuffle");
        scope.rng().shuffle(items.begin(), items.end());
    } else {
        g_engine_rng.shuffle(items.begin(), items.end());
    }
    return ctx.ret(ctx.args[0]);
}

// Empties the array ITSELF, so every holder of it sees it empty. A small array keeps its capacity for the next fill; a
// big one gives it back, like a big map (map.clear): a frame that lives as long as the program would pin it for good.
static int arr_clear(CallCtx& ctx) {
    arr_check(ctx, 1, "clear: expected (array)");
    std::vector<Value>& items = ctx.args[0].aptr->items;
    if (items.capacity() > ArrayPool::POOL_MAX_CAP)
        std::vector<Value>{}.swap(items);
    else
        items.clear();
    return ctx.ret(ctx.args[0]);
}

// The first and the last element, nil for an empty array.
static int arr_first(CallCtx& ctx) {
    arr_check(ctx, 1, "first: expected (array)");
    return ctx.ret(ctx.args[0].array_get(1));
}

static int arr_last(CallCtx& ctx) {
    arr_check(ctx, 1, "last: expected (array)");
    int64_t size = ctx.args[0].array_size();
    return ctx.ret(size > 0 ? ctx.args[0].array_get(size) : Value{});
}

// The result of concat and repeat may not be longer than an array can be: a refusal, not a slow allocation.
static void arr_check_size(double total, const char* fn) {
    if (total > (double)k_array_max)
        throw std::runtime_error(std::string(fn) + ": result longer than " + std::to_string(k_array_max) + " elements");
}

// Every argument must be an array: a nil or a number there is a mistake, not an empty list.
static int arr_concat(CallCtx& ctx) {
    arr_check(ctx, 1, "concat: expected (array, array...)");
    size_t total = 0;
    for (int i = 0; i < ctx.argc; i++) {
        if (!ctx.args[i].is_array())
            throw std::runtime_error("array.concat: argument " + std::to_string(i + 1) + " expected array, got " +
                                     ctx.args[i].type_name());
        total += ctx.args[i].aptr->items.size();
    }
    arr_check_size((double)total, "array.concat");
    Value result = Value::make_array();
    std::vector<Value>& out = result.aptr->items;
    out.reserve(total);
    for (int i = 0; i < ctx.argc; i++) {
        const std::vector<Value>& items = ctx.args[i].aptr->items;
        out.insert(out.end(), items.begin(), items.end());
    }
    return ctx.ret(result);
}

// The elements are SHARED, not duplicated, as everywhere in the language: `[[]].repeat(3)` is the same array three times.
static int arr_repeat(CallCtx& ctx) {
    arr_check(ctx, 1, "repeat: expected (array, count)");
    double count = count_arg(ctx.args, ctx.argc, 1, "array.repeat");
    const std::vector<Value>& items = ctx.args[0].aptr->items;
    Value result = Value::make_array();
    if (count <= 0 || items.empty())
        return ctx.ret(result);
    // In double, before any cast: a huge count would overflow the product in size_t and pass the ceiling.
    arr_check_size(count * (double)items.size(), "array.repeat");
    const size_t n = (size_t)count;
    std::vector<Value>& out = result.aptr->items;
    if (items.size() == 1) {   // the way a program makes a table: one fill, not n insertions
        out.assign(n, items[0]);
        return ctx.ret(result);
    }
    out.reserve(n * items.size());
    for (size_t i = 0; i < n; i++)
        out.insert(out.end(), items.begin(), items.end());
    return ctx.ret(result);
}

// overwrite(at, source [, from [, count]]): a block of `source` written over the elements that are there, in place. The
// array does not grow: a block that goes past either end is a mistake in the numbers, not a longer array. The source
// may be the array itself, whatever way the two parts overlap.
static int arr_overwrite(CallCtx& ctx) {
    const char* fn = "array.overwrite";
    arr_check(ctx, 3, "overwrite: expected (array, index, array[, from[, count]])");
    if (!ctx.args[2].is_array())
        throw std::runtime_error("array.overwrite: argument 3 expected array, got " +
                                 std::string(ctx.args[2].type_name()));
    std::vector<Value>& items = ctx.args[0].aptr->items;
    const std::vector<Value>& source = ctx.args[2].aptr->items;
    const long long size = (long long)items.size();
    const long long source_size = (long long)source.size();
    const long long at = whole_arg(ctx.args, ctx.argc, 1, fn, "index", 1, size + 1);
    const long long from = ctx.argc > 3 ? whole_arg(ctx.args, ctx.argc, 3, fn, "start", 1, source_size + 1) : 1;
    const long long rest = source_size - from + 1;
    const long long count = ctx.argc > 4 ? whole_arg(ctx.args, ctx.argc, 4, fn, "count", 0, rest) : rest;
    if (count > size - at + 1)
        throw std::runtime_error("array.overwrite: " + std::to_string(count) + " elements from index " +
                                 std::to_string(at) + " go past the end (" + std::to_string(size) + ")");
    const auto first = source.begin() + (from - 1);
    const auto target = items.begin() + (at - 1);
    if (&items == &source && at > from)
        std::copy_backward(first, first + count, target + count);
    else
        std::copy(first, first + count, target);
    return ctx.ret(ctx.args[0]);
}

// The higher-order members below COPY the array and the function out of `ctx.args` before running
// any Ollin code: `call_value` can grow the register file, which reallocates it, and a reference
// into it would then dangle — `[1, 2, 3].map(f)` with a deeply recursive `f` gave back nil values.
// Copying the array Value keeps the same Array*, so `sort` still sorts in place.
static int arr_map(CallCtx& ctx) {
    arr_check(ctx, 2, "map: expected (array, fn)");
    Value arr = ctx.args[0];
    Value fn = ctx.args[1];
    int64_t n = arr.array_size();
    Value result = Value::make_array();
    for (int64_t i = 0; i < n; i++) {
        Value val = arr.array_get(i + 1);
        Value idx((int64_t)(i + 1));
        Value args[2] = {val, idx};
        result.array_push(ctx.vm->call_value(fn, args, 2));
    }
    return ctx.ret(result);
}

static int arr_filter(CallCtx& ctx) {
    arr_check(ctx, 2, "filter: expected (array, fn)");
    Value arr = ctx.args[0];
    Value fn = ctx.args[1];
    int64_t n = arr.array_size();
    Value result = Value::make_array();
    for (int64_t i = 0; i < n; i++) {
        Value val = arr.array_get(i + 1);
        Value idx((int64_t)(i + 1));
        Value args[2] = {val, idx};
        if (!is_falsy(ctx.vm->call_value(fn, args, 2)))
            result.array_push(val);
    }
    return ctx.ret(result);
}

static int arr_reduce(CallCtx& ctx) {
    arr_check(ctx, 3, "reduce: expected (array, fn, init)");
    Value arr = ctx.args[0];
    Value fn = ctx.args[1];
    Value acc = ctx.args[2];
    int64_t n = arr.array_size();
    for (int64_t i = 0; i < n; i++) {
        Value val = arr.array_get(i + 1);
        Value idx((int64_t)(i + 1));
        Value args[3] = {acc, val, idx};
        acc = ctx.vm->call_value(fn, args, 3);
    }
    return ctx.ret(acc);
}

// In-place stable sort. Without a comparator the order is by TYPE RANK (nil < numbers < strings
// < the rest), then by value within a rank.
static int arr_sort(CallCtx& ctx) {
    arr_check(ctx, 1, "sort: expected (array[, cmp])");
    Value arr = ctx.args[0];
    if (ctx.argc >= 2 && ctx.args[1].is_callable()) {
        Value fn = ctx.args[1];
        VM* vm = ctx.vm;
        // An exception thrown by the comparator cannot cross stable_sort (that would be UB), so it
        // is captured, a stable order is returned, and it is rethrown afterwards.
        std::exception_ptr ex;
        std::stable_sort(arr.aptr->items.begin(), arr.aptr->items.end(), [&fn, vm, &ex](const Value& a, const Value& b) {
            if (ex)
                return false;
            try {
                Value args[2] = {a, b};
                return !is_falsy(vm->call_value(fn, args, 2));
            } catch (...) {
                ex = std::current_exception();
                return false;
            }
        });
        if (ex)
            std::rethrow_exception(ex);
    } else {
        auto type_rank = [](const Value& v) -> int {
            if (v.is_nil())
                return 0;
            if (v.is_integer() || v.is_float())
                return 1;
            if (v.is_string())
                return 2;
            return 3;
        };
        std::stable_sort(arr.aptr->items.begin(), arr.aptr->items.end(), [&type_rank](const Value& a, const Value& b) {
            int ra = type_rank(a), rb = type_rank(b);
            if (ra != rb)
                return ra < rb;
            if (ra == 1)
                return a.as_num() < b.as_num();
            if (ra == 2)
                return a.as_string() < b.as_string();
            return false;
        });
    }
    return ctx.ret(arr);
}

// array.join([separator]): every element as one text, the separator between them — the inverse
// of string.split.
//
// The conversion is BASIC and calls NOTHING back: an instance wears its class name and its __str
// is never run. So no Ollin code executes inside this loop, the register file cannot move under
// it, and there is none of the copying the higher-order members above have to do.
static int arr_join(CallCtx& ctx) {
    arr_check(ctx, 1, "join: expected (array [, separator])");
    std::string sep;
    if (ctx.argc >= 2) {
        if (!ctx.args[1].is_string())
            throw std::runtime_error("array.join: the separator must be a string");
        sep = ctx.args[1].as_string();
    }
    const Value& arr = ctx.args[0];
    int64_t n = arr.array_size();
    std::string out;
    for (int64_t i = 1; i <= n; i++) {
        if (i > 1)
            out += sep;
        out += value_to_string_plain(arr.array_get(i));
    }
    return ctx.ret(Value(out));
}

Value make_array_module() {
    return MapBuilder()
        .fn("len", arr_len)
        .fn("push", arr_push)
        .fn("enqueue", arr_push)
        .fn("pop", arr_pop)
        .fn("dequeue", arr_dequeue)
        .fn("insert", arr_insert)
        .fn("delete", arr_delete)
        .fn("remove", arr_remove)
        .fn("indexOf", arr_index_of)
        .fn("has", arr_has)
        .fn("map", arr_map)
        .fn("filter", arr_filter)
        .fn("reduce", arr_reduce)
        .fn("sort", arr_sort)
        .fn("copy", arr_copy)
        .fn("repeat", arr_repeat)
        .fn("concat", arr_concat)
        .fn("overwrite", arr_overwrite)
        .fn("reverse", arr_reverse)
        .fn("shuffle", arr_shuffle)
        .fn("clear", arr_clear)
        .fn("first", arr_first)
        .fn("last", arr_last)
        .fn("join", arr_join)
        .done();
}
