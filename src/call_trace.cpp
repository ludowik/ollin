#include "vm.h"
#include <string>
#include <unordered_map>
#include <vector>

// Where an error nothing catches happened: its line, and the calls that led there. In a file of its own, as coroutine.cpp is and for
// the same reason: the code of the hot loop is sensitive to everything compiled next to it.

// A runaway recursion has thousands of calls: the last ones show it, the first ones say where it began.
static constexpr size_t k_newest = 10;
static constexpr size_t k_oldest = 3;

bool VM::nothing_catches() const {
    if (!handler_stack.empty())
        return false;
    for (const Coroutine* co = current_co_; co != nullptr; co = co->resumer)
        if (!co->st->handler_stack.empty()) // the state of whoever resumed it, while it runs
            return false;
    return true;
}

std::string VM::call_trace() const {
    // The instruction each live call has reached, innermost first: each is also where the one before it was called. `ip` is past the
    // instruction that runs.
    std::vector<CodeAddr> reached;
    auto walk = [&reached](const std::vector<Frame>& frames, uint32_t at) {
        for (size_t i = frames.size(); i-- > 0;) {
            reached.push_back(at > 0 ? at - 1 : 0);
            at = frames[i].return_ip;
        }
    };
    walk(call_stack, ip);
    for (const Coroutine* co = current_co_; co != nullptr; co = co->resumer)
        walk(co->st->call_stack, co->st->ip);

    // What an instruction says of the calls it is in, asked once each: a deep recursion passes through few of them.
    struct Inside {
        std::string inlined; // the calls whose body the compiler wrote in their place, which have no frame: whole lines
        int func;
        size_t calls; // those, and the function itself
    };
    std::unordered_map<CodeAddr, Inside> known;
    auto inside = [&](CodeAddr pc) -> const Inside& {
        auto [it, is_new] = known.try_emplace(pc);
        Inside& in = it->second;
        if (!is_new)
            return in;
        in.func = ch->function_at(pc);
        in.calls = in.func >= 0 ? 1 : 0;
        for (const InlinedCall& call : ch->inlined_calls)
            if (call.start <= pc && pc < call.end) {
                in.inlined += "\n    in " + call.name + ", called at " + call.loc.str(ch->source_files);
                ++in.calls;
            }
        return in;
    };

    // The two ends are whole frames, so as not to cut the calls written inside one.
    size_t newest = 0, oldest = reached.size(), skipped = 0;
    for (size_t shown = 0; newest < oldest && shown < k_newest; ++newest)
        shown += inside(reached[newest]).calls;
    for (size_t shown = 0; newest < oldest && shown < k_oldest; --oldest)
        shown += inside(reached[oldest - 1]).calls;
    for (size_t i = newest; i < oldest; ++i)
        skipped += inside(reached[i]).calls;

    std::string out;
    for (size_t i = 0; i < reached.size(); ++i) {
        if (i == newest && skipped > 0) {
            out += "\n    ... " + std::to_string(skipped) + (skipped == 1 ? " more call" : " more calls");
            i = oldest;
        }
        const Inside& in = inside(reached[i]);
        out += in.inlined;
        if (in.func < 0)
            continue; // the top level
        out += "\n    in " + ch->func_debug[in.func].name;
        if (i + 1 < reached.size()) // else the engine calls it, as it does draw
            out += ", called at " + ch->lines[reached[i + 1]].str(ch->source_files);
    }
    return out;
}

std::string VM::err_line() const {
    uint32_t idx = ip > 0 ? ip - 1 : 0;
    return idx < ch->lines.size() ? ch->lines[idx].str(ch->source_files) : "?";
}

void VM::throw_located(const std::string& bare) const {
    throw OllinError(err_line() + ": " + bare + (nothing_catches() ? call_trace() : std::string()), bare);
}
