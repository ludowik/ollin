#pragma once
#include "collections/fixed_pool.h"
#include "opcode.h" // FuncIdx: a closure names its function exactly as CALL_FUNC does
#include <cstdint>
#include <memory>
#include <vector>

// Included from the bottom of chunk.h, where Value is a complete type.

struct Upvalue {
    int refcount = 1;
    bool closed = false;
    int frame_base = 0;
    int reg_idx = 0;
    // The register file the variable lives in while the upvalue is open: the main program's or a coroutine's, each a
    // block that never moves (VM::execute and grow_regs). An open upvalue is read and written here, NOT through the VM's
    // current `regs`, which belongs to whichever coroutine runs now and is not necessarily the one that owns the variable.
    Value* file = nullptr;
    Value val; // holds value after close
};

// Same shape as MapPool/ArrayPool (collections/map.h): a small fixed-capacity free list, so a
// closure created and dropped in a tight loop no longer pays a malloc/free pair per upvalue.
// REENTRANCY, same rule as those pools: releasing `val` can itself release a Closure whose
// upvalues come back through THIS pool (a closed-over variable holding another closure), so `n`
// is read again AFTER that release, never cached before it.
struct UpvaluePool {
    static constexpr int CAP = 64;
    FixedPool<Upvalue, CAP> pool;

    Upvalue* acquire() {
        if (Upvalue* u = pool.take()) {
            u->refcount = 1;
            u->closed = false;
            // frame_base/reg_idx/file are NOT reset here: MAKE_CLOSURE's only caller overwrites all three
            // unconditionally right after acquire() returns, so resetting them first was dead
            // work on every capture.
            return u; // val already cleared by release()
        }
        return new Upvalue();
    }
    void release(Upvalue* u) {
        u->val = Value(); // let go of whatever it held; see the reentrancy note above
        pool.store_or_delete(u);
    }
};
// A NAMESPACE-scope inline variable, not a function-local static: the latter carries a
// thread-safe initialization guard checked on EVERY call, and this accessor is called from
// close_upvals() — the hottest path in the VM, run on every function return whether or not
// the frame ever opened an upvalue. Measured cost of that guard alone: +14 % on run_goto's
// machine code size and +11 pp of `fib`'s time, a benchmark that never creates a closure
// (bisected against the commit that introduced this pool).
inline UpvaluePool s_upvalue_pool;
inline UpvaluePool& upvalue_pool() {
    return s_upvalue_pool;
}

// Closes an upvalue if it is open — its value moves from the register it names into its own — and lets go of one reference to it.
// For the cold paths (a coroutine's frames being freed); the hot ones (VM::close_upvals) spell it out.
inline void close_and_release(Upvalue* uv) {
    if (!uv->closed) {
        uv->val = uv->file[uv->frame_base + uv->reg_idx];
        uv->closed = true;
    }
    if (--uv->refcount == 0)
        upvalue_pool().release(uv);
}

struct Closure {
    int refcount = 1;
    FuncIdx func_idx;
    std::vector<Upvalue*> upvals;

    explicit Closure(FuncIdx fi) : func_idx(fi) {
    }
    ~Closure() {
        release_upvals();
    }
    // Owns ref-counted Upvalue*, hence non-copyable: a copy would share the pointers without
    // retaining them and the second release would double-free. Always handled through
    // Closure* (pool-acquired or new, refcount), never by value.
    Closure(const Closure&) = delete;
    Closure& operator=(const Closure&) = delete;

    // Decrements each captured upvalue's refcount, returning the ones that reach zero to
    // UpvaluePool, then empties the vector (capacity kept, as Map keeps its buckets — a closure
    // recycled by ClosurePool needs the same slots again more often than not). Shared by the
    // destructor (a Closure not recycled, or one whose pool was full) and by
    // ClosurePool::release, where the Closure object itself survives.
    void release_upvals() {
        for (auto* u : upvals)
            if (--u->refcount == 0)
                upvalue_pool().release(u);
        upvals.clear();
    }
};

// Same free-list shape as UpvaluePool, for the same reason: MAKE_CLOSURE runs once per closure
// created, and a tight loop returning one (a factory function, say) was a malloc and a free for
// what is otherwise a handful of pointer writes. `upvals` holds only pointers, never the
// captured data itself, so — unlike a Map's buckets — there is no scenario where recycling a
// Closure pins down a large buffer; no size cutoff is needed here.
struct ClosurePool {
    static constexpr int CAP = 64;
    FixedPool<Closure, CAP> pool;

    Closure* acquire(FuncIdx fi) {
        if (Closure* c = pool.take()) {
            c->refcount = 1;
            c->func_idx = fi;
            return c; // upvals already emptied by release()
        }
        return new Closure(fi);
    }
    void release(Closure* c) {
        // REENTRANCY: release_upvals() can re-enter this pool (an upvalue's closed value may
        // itself be a Closure whose refcount just hit zero) — see FixedPool.
        c->release_upvals();
        pool.store_or_delete(c);
    }
};
// Same reason as upvalue_pool(): a namespace-scope inline variable, not a function-local
// static, to avoid the per-call thread-safe-initialization guard.
inline ClosurePool s_closure_pool;
inline ClosurePool& closure_pool() {
    return s_closure_pool;
}

// A frame's hold on the closure it runs. The frame reads its captured upvalues straight from it
// (the vector of a closure never changes once built), and the retain keeps them alive if the script
// drops the last other reference to the running closure.
class ClosureRef {
  public:
    ClosureRef() = default;
    explicit ClosureRef(Closure* c) : p_(c) {
        ++c->refcount;
    }
    ClosureRef(ClosureRef&& o) noexcept : p_(o.p_) {
        o.p_ = nullptr;
    }
    ClosureRef& operator=(ClosureRef&& o) noexcept {
        if (this != &o) {
            drop();
            p_ = o.p_;
            o.p_ = nullptr;
        }
        return *this;
    }
    ClosureRef(const ClosureRef&) = delete;
    ClosureRef& operator=(const ClosureRef&) = delete;
    ~ClosureRef() {
        drop();
    }
    explicit operator bool() const {
        return p_ != nullptr;
    }
    Closure* operator->() const {
        return p_;
    }
    Closure* get() const {
        return p_;
    }

  private:
    Closure* p_ = nullptr;
    void drop() {
        if (p_ && --p_->refcount == 0)
            release_cold(p_);
    }
    // Out of line, so the test above is all that the hot path (every return) carries.
    [[gnu::noinline]] static void release_cold(Closure* c) {
        closure_pool().release(c);
    }
};

// Owns the vector of the upvalues a frame has opened, almost always none. A std::unique_ptr's
// destructor was a call of its own on every return; this one is the null test, inline.
class OpenUpvals {
  public:
    OpenUpvals() = default;
    OpenUpvals(OpenUpvals&& o) noexcept : p_(o.p_) {
        o.p_ = nullptr;
    }
    OpenUpvals(const OpenUpvals&) = delete;
    OpenUpvals& operator=(const OpenUpvals&) = delete;
    OpenUpvals& operator=(OpenUpvals&&) = delete;
    ~OpenUpvals() {
        if (__builtin_expect(p_ != nullptr, 0))
            destroy(p_);
    }
    explicit operator bool() const {
        return p_ != nullptr;
    }
    std::vector<Upvalue*>& operator*() const {
        return *p_;
    }
    std::vector<Upvalue*>* operator->() const {
        return p_;
    }
    void create() {
        p_ = new std::vector<Upvalue*>();
    }

  private:
    std::vector<Upvalue*>* p_ = nullptr;
    [[gnu::noinline]] static void destroy(std::vector<Upvalue*>* v) {
        delete v;
    }
};

// Pairs with std::unique_ptr for exception safety at the one construction site (MAKE_CLOSURE):
// if capturing an upvalue throws partway through, the partially-built Closure is returned to the
// pool — its already-retained upvalues correctly released by release_upvals() — instead of
// leaking or being freed outright.
struct ClosurePoolDeleter {
    void operator()(Closure* c) const {
        closure_pool().release(c);
    }
};
using ClosureGuard = std::unique_ptr<Closure, ClosurePoolDeleter>;
