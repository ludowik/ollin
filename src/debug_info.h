#pragma once
#include "chunk.h"
#include <memory>
#include <string>
#include <utility>
#include <vector>

// An element as it is written after the name of its container: `.field`, or `[2]`.
std::string element_path(const Value& key);

// What the compiler knows and the VM does not need: kept out of the Chunk.
struct DebugInfo {
    using Names = std::vector<std::pair<std::string, int>>; // a variable, and its register or its upvalue index
    struct Marker {
        SourceLoc loc;
        int func;     // index in Chunk::funcs, -1 for the top level
        CodeAddr pc;
        std::shared_ptr<const Names> locals; // those visible there, shared by the statements that see the same ones
        std::vector<std::string> writes;     // what the statement assigns: `x`, `obj.field`, `list[2]`
    };
    std::vector<Marker> markers; // in the order of the code
    std::vector<Names> captured; // per function
    std::vector<Names> outer;    // per function, the locals of those around it, innermost first; -1, or a register of the top level
    std::vector<FuncDebug> funcs;
    std::shared_ptr<const Names> program = std::make_shared<Names>(); // the variables of the top level once it has run
};
