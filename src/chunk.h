#pragma once
#include "opcode.h"
#include "source_loc.h"
#include "value.h"
#include <cstdint>
#include <functional>
#include <string>
#include <unordered_map>
#include <vector>

struct UpvalDesc {
    bool is_local; // true = capture local reg from enclosing frame; false = pass through upval
    Field idx;     // register index (is_local) or upvalue index of enclosing closure
};

// The name of a function and where its body is: read to say where an error happened (call_trace.cpp), and by the disassembler and
// the debugger. Apart from FuncProto, which every call reads.
struct FuncDebug {
    std::string name;
    CodeAddr end = 0; // where it starts is FuncProto::addr
};

// A call whose body the compiler wrote in its place (Compiler::emit_inline): the code from `start` to `end`, called at `loc`.
struct InlinedCall {
    std::string name;
    CodeAddr start = 0;
    CodeAddr end = 0;
    SourceLoc loc;
};

struct FuncProto {
    CodeAddr addr = 0;
    Field n_fixed = 0;
    bool variadic = false;
    bool is_static = false;
    PoolIdx defaults_idx = 0;
    Field reg_count = 0;
    std::vector<UpvalDesc> upvals;
};

// Constant-pool key: strict on the tag AND on the raw bits of the union. Do NOT reuse
// ValueEqual (map keys) here — it merges INTEGER(1) with FLOAT(1.0), which would load a value
// of the wrong type. Likewise int 0, float 0.0 and nil share zeroed bits but differ by tag,
// so they must stay distinct entries.
struct ConstKey {
    Value::Tag tag;
    uint64_t bits;
    bool operator==(const ConstKey& o) const {
        return tag == o.tag && bits == o.bits;
    }
};
struct ConstKeyHash {
    size_t operator()(const ConstKey& k) const {
        return (std::hash<uint64_t>{}(k.bits) * 31u) ^ k.tag;
    }
};

// A switch whose case values are all integers known at compile time: the arm is reached by
// INDEXING instead of by comparing the subject against each value in turn. `targets` holds one
// address per value from `base` on.
struct SwitchTable {
    int64_t base = 0;
    std::vector<CodeAddr> targets; // one address per value from `base` on; a hole holds else_addr
    CodeAddr else_addr = 0;        // a number that matches no case
    // Anything that is NOT a number: the comparison chain, kept as a slow path. A subject can be
    // an instance whose `__eq` decides the match, and only the chain can call it.
    CodeAddr other_addr = 0;
};

struct Chunk {
    std::vector<Instr> code;
    std::vector<SourceLoc> lines; // parallel to code[] — source file+line per instruction
    std::vector<std::string> source_files;
    std::vector<Value> constants;
    std::unordered_map<ConstKey, PoolIdx, ConstKeyHash> const_map_; // constant dedup
    std::vector<std::string> identifiers;
    std::unordered_map<std::string, PoolIdx> identifier_map_;
    std::vector<std::vector<Value>> func_defaults;
    std::vector<FuncProto> funcs;
    Field top_reg_count = 8;
    int current_line_ = 0;
    int current_file_idx_ = 0;
    std::vector<SwitchTable> switch_tables;
    std::vector<FuncDebug> func_debug;       // one per function, in the order of `funcs`
    std::vector<InlinedCall> inlined_calls;  // one inside another: the inner one first

    void set_line(int l, int fi = -1) {
        current_line_ = l;
        if (fi >= 0)
            current_file_idx_ = fi;
    }

    // The index of an identifier, or -1. The name-to-index table is already built by
    // add_identifier, so nothing needs to scan `identifiers` comparing strings.
    int identifier_index(const std::string& name) const {
        auto it = identifier_map_.find(name);
        return it == identifier_map_.end() ? -1 : (int)it->second;
    }

    // The innermost function whose body holds the instruction `pc`, or -1: the top level.
    int function_at(CodeAddr pc) const;

    PoolIdx add_constant(Value v);
    PoolIdx add_identifier(const std::string& name);
    PoolIdx add_func_defaults(std::vector<Value> defs);
    FuncIdx add_func(FuncProto fp);

    void emit(Instr i);
    size_t emit_jump(Op op, uint64_t a = 0);
    void patch_jump(size_t pos, uint64_t target);
    void patch_jumps(const std::vector<size_t>& list, uint64_t target);
    size_t current_pos() const {
        return code.size();
    }
};
