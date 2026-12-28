#pragma once
// The debugger, in the DEBUG ENGINE only (OLLIN_DEBUGGER, a build of its own: `ollin_debug`, docs/wasm/ollin-debug.*). The
// normal engine holds none of it, neither the opcode nor a test, because one more handler in run_goto costs every program.
// The compiler puts a DEBUG instruction before each statement; at one of them the program may stop, and it waits INSIDE the
// handler, on the processor's own stack, so it can stop anywhere, under a native function (sort, map) included.
#include "debug_expression.h"
#include "debug_info.h"
#include <functional>
#include <map>
#include <memory>
#include <set>
#include <string>
#include <vector>

class VM;

class Debugger {
  public:
    // Gives the host a message (JSON) and waits for its next command. A stop sends the state of the program, and goes on
    // sending the answers to `frame` and `expand` until a command makes the program run again.
    std::function<std::string(const std::string&)> wait;
    // Lets the host live during a long computation, and gives the commands that came meanwhile, one a line.
    std::function<std::string()> breathe;

    // `entry_file`: the index of the program's own file.
    void load(DebugInfo info, const Chunk& chunk, int entry_file);
    // breakpoints {"file": [line or {"line": n, "condition": "…"}]} | pause: accepted at any time. | entry: a pause at the first statement of the program's
    // own file, which the top level of its imports comes before.
    // | watch ["expression"]: what `watched` tells at each stop; accepted at any time.
    void command(const std::string& text);
    void at_marker(VM& vm, Wide index);
    // An error happens, with the program still as it was. If nothing is going to catch it the program stops there, and
    // whatever runs it again lets the error end it.
    void at_error(VM& vm, const std::string& message);
    bool nothing_catches(const VM& vm) const;
    // The program's top level ends: the variables its functions captured leave their registers.
    void top_level_ends(VM& vm);
    // The host has just had the hand: the next breathe is a whole period away.
    void breathed();

  private:
    enum class Step { NONE, INTO, OVER, OUT, PAUSE, ENTRY };
    struct Place { // a paused call, innermost first
        std::string name;
        int marker = -1;
        const Value* regs = nullptr;
        const Closure* closure = nullptr;
    };
    struct Release {
        void operator()(Upvalue* uv) const {
            close_and_release(uv);
        }
    };

    DebugInfo info_;
    std::vector<std::string> files_;
    int entry_file_ = 0;
    struct Breakpoint {
        int line;
        std::shared_ptr<const Expression> condition; // none: it always stops
    };
    std::map<std::string, std::vector<Breakpoint>> breakpoints_;
    struct Armed {
        bool on = false;
        bool always = false;
        std::vector<std::shared_ptr<const Expression>> conditions; // any of them stops
    };
    std::vector<Armed> armed_; // per marker
    std::vector<std::pair<std::string, Expression>> watched_;
    Step step_ = Step::NONE;
    size_t step_depth_ = 0;
    Wide last_marker_ = 0;
    double last_breath_ = 0;
    unsigned since_check_ = 0;
    const Value* program_regs_ = nullptr;
    std::map<int, std::unique_ptr<Upvalue, Release>> program_captured_;
    std::vector<Place> places_; // the innermost ones, a page of them at most
    std::vector<Place> last_places_; // those of the last stop: only compared, their pointers may be dead
    // What was shown at the last stop, to tell what a step has changed: the text of each variable and, for a container of a
    // page at most, of each element, under the scope they are in.
    std::map<std::string, std::map<std::string, std::string>> last_texts_;
    std::vector<Value> refs_; // the containers shown at this stop, which `expand` names by their index

    void arm();
    bool asked_to_pause() const;
    bool reaches(const VM& vm, Wide index, std::string& trouble) const;
    bool step_ends(Wide index, size_t depth) const;
    const Value& program_variable(int reg) const;
    const Value* find(const VM& vm, const Place& place, const std::string& name) const;
    void converse(VM& vm, Value message);
    int marker_before(CodeAddr pc, int func) const;
    int function_at(CodeAddr pc) const;
    void find_places(VM& vm);
    // The messages, as values that become JSON.
    Value state(const VM& vm, const char* reason);
    using Variables = std::vector<std::pair<std::string, const Value*>>;
    Value scopes(const VM& vm, size_t place);
    std::vector<std::pair<std::string, Variables>> visible(const VM& vm, size_t place) const;
    std::set<std::string> just_written() const;
    Value changes(const std::vector<std::pair<std::string, Variables>>& groups);
    Value watched(const VM& vm, size_t place);
    Value expand(size_t ref, size_t from);
    Value variable(const std::string& name, const Value& v);
};

Debugger& debugger();
