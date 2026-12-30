#pragma once
// A coroutine: a function that can be suspended in the middle of its body and resumed later, with its locals as they
// were. STACKLESS, as in Lua: it has no stack of the processor, only the state the VM already keeps in members — a
// register file, a stack of call frames, the error handlers that are open, the instruction pointer. Resuming swaps that
// state into the VM, suspending swaps it back (VM::swap_exec_state), so it costs a handful of pointer exchanges and
// works the same natively and in WASM.
//
// The state lives in `st` while the coroutine is NOT running. While it runs, `st` holds the RESUMER's state instead —
// the swap is symmetric, which is why there is one function for both directions.
#include <memory>
#include <vector>

struct CoState; // the saved execution state, defined in vm.h with the VM types it is made of

struct Coroutine {
    int refcount = 1;
    enum Status : uint8_t { SUSPENDED, RUNNING, NORMAL, DEAD };
    Status status = SUSPENDED;
    Value fn; // the body, until the coroutine is first resumed: nil from then on, which is how a resume tells a start from a continuation
    std::unique_ptr<CoState> st;
    Coroutine* resumer = nullptr; // while it runs: the coroutine that resumed it, nullptr for the main program

    // What passes between a resume and a yield, on the side of the coroutine: `xfer` holds the values a resume hands back to its
    // caller, the ones the coroutine yielded or returned (it keeps its capacity from one resume to the next); the next resume writes
    // ITS values where the yield call would have put its results.
    std::vector<Value> xfer;
    int yield_base = -1; // index in the coroutine's register file of the first result slot of the pending yield
    int yield_cap = 0;   // how many result slots that call may write

    Coroutine();
    ~Coroutine(); // out of line: CoState is incomplete here. It lets go of the state, closing the upvalues of the frames first

    Coroutine(const Coroutine&) = delete;
    Coroutine& operator=(const Coroutine&) = delete;

    static const char* status_name(Status s) {
        switch (s) {
        case SUSPENDED:
            return "suspended";
        case RUNNING:
            return "running";
        case NORMAL:
            return "normal";
        default:
            return "dead";
        }
    }
};

// Called when the last reference goes (Value::release_cold).
void coroutine_destroy(Coroutine* co);

// A new reference to a coroutine, as a value.
inline Value coroutine_value(Coroutine* co) {
    ++co->refcount;
    return Value::make_coroutine(co);
}
