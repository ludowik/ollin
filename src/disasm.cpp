#include "disasm.h"
#include "modules/json_module.h"
#include "vm.h" // value_to_string_plain
#include <algorithm>
#include <cstdio>
#include <sstream>
#include <vector>

namespace {

// How the operands of an opcode read. A matter of DISPLAY only: the encoding is ABC, ABx or Bx, and the form adds
// what a field stands for — a constant, a global, a function, a code address.
enum class OpForm {
    NONE,
    A,
    AB,
    ABC,
    ABX_K,      // Bx is a constant
    ABX_ID,     // Bx is a global's name
    ABX_JUMP,   // Bx is a code address
    ABX_FUNC,   // Bx is a function
    ABX_CLASS,  // Bx is the constant of a class name, shifted by one, its low bit telling of a parent
    ABX_SWITCH, // Bx is a switch table
    BX_JUMP,    // Bx alone, a code address
    BX,         // Bx alone, a plain number
    ABC_K,      // C is a constant
    ABC_KB,     // B is a constant
    ABC_FUNC,   // B is a function
};

struct OpInfo {
    const char* name;
    OpForm form;
};

const OpInfo k_ops[] = {
#define OLLIN_OP_INFO(name, form) {#name, OpForm::form},
    OLLIN_OPCODES(OLLIN_OP_INFO)
#undef OLLIN_OP_INFO
};
constexpr size_t k_op_count = sizeof(k_ops) / sizeof(k_ops[0]);

const OpInfo* op_info(OpByte op) {
    return op < k_op_count ? &k_ops[op] : nullptr;
}

std::string count(size_t n, const char* noun) {
    return std::to_string(n) + " " + noun + (n == 1 ? "" : "s");
}

std::string constant_text(const Chunk& ch, uint64_t idx) {
    if (idx >= ch.constants.size())
        return "<no constant " + std::to_string(idx) + ">";
    const Value& v = ch.constants[idx];
    return v.is_string() ? json_encode(v, "--dump") : value_to_string_plain(v);
}

std::string function_text(const Chunk& ch, const std::vector<FuncDebug>& funcs, uint64_t idx) {
    if (idx >= ch.funcs.size())
        return "<no function " + std::to_string(idx) + ">";
    return "function " + std::to_string(idx) + " " + funcs[idx].name;
}

std::string identifier_text(const Chunk& ch, uint64_t idx) {
    return idx < ch.identifiers.size() ? ch.identifiers[idx] : "<no identifier " + std::to_string(idx) + ">";
}

// The text after the opcode: the operands, then a comment saying what they stand for.
std::string operands(const Chunk& ch, const std::vector<FuncDebug>& funcs, Instr in, int skipped) {
    uint64_t a = i_a(in), b = i_b(in), c = i_c(in), bx = i_bx(in);
    const OpInfo* info = op_info(i_op(in));
    OpForm form = info ? info->form : OpForm::NONE;
    std::ostringstream text;
    switch (form) {
    case OpForm::NONE:
        break;
    case OpForm::A:
        text << a;
        break;
    case OpForm::AB:
        text << a << " " << b;
        break;
    case OpForm::ABC:
    case OpForm::ABC_K:
    case OpForm::ABC_KB:
    case OpForm::ABC_FUNC:
        text << a << " " << b << " " << c;
        break;
    case OpForm::ABX_K:
    case OpForm::ABX_ID:
    case OpForm::ABX_FUNC:
    case OpForm::ABX_CLASS:
    case OpForm::ABX_SWITCH:
        text << a << " " << bx;
        break;
    case OpForm::ABX_JUMP:
        text << a << " ->" << bx;
        break;
    case OpForm::BX_JUMP:
        text << "->" << bx;
        break;
    case OpForm::BX:
        text << bx;
        break;
    }
    std::string note;
    switch (form) {
    case OpForm::ABX_K:
        note = constant_text(ch, bx);
        break;
    case OpForm::ABX_ID:
        note = identifier_text(ch, bx);
        break;
    case OpForm::ABX_FUNC:
        note = function_text(ch, funcs, bx);
        break;
    case OpForm::ABX_CLASS:
        note = "class " + constant_text(ch, bx >> 1) + ((bx & 1) ? ", parent in " + std::to_string(a) : "");
        break;
    case OpForm::ABX_SWITCH:
        if (bx < ch.switch_tables.size()) {
            const SwitchTable& t = ch.switch_tables[bx];
            std::ostringstream n;
            n << "table " << bx << ": " << t.base << ".." << (t.base + (int64_t)t.targets.size() - 1) << " ->";
            for (CodeAddr target : t.targets)
                n << " " << target;
            n << ", else ->" << t.else_addr << ", not a number ->" << t.other_addr;
            note = n.str();
        }
        break;
    case OpForm::BX_JUMP:
        // The JUMP in front of a function body is not control flow of this function: it skips the body.
        if (skipped >= 0)
            note = "skips " + function_text(ch, funcs, (uint64_t)skipped);
        break;
    case OpForm::ABC_K:
        note = constant_text(ch, c);
        break;
    case OpForm::ABC_KB:
        note = constant_text(ch, b);
        break;
    case OpForm::ABC_FUNC:
        note = function_text(ch, funcs, b);
        break;
    default:
        break;
    }
    std::string s = text.str();
    if (!note.empty()) {
        s.resize(std::max<size_t>(s.size(), 14), ' ');
        s += " ; " + note;
    }
    return s;
}

void instruction_line(std::ostringstream& out, const Chunk& ch, const std::vector<FuncDebug>& funcs, size_t pc,
                      int skipped) {
    Instr in = ch.code[pc];
    const OpInfo* info = op_info(i_op(in));
    std::string name = info ? info->name : "<opcode " + std::to_string(i_op(in)) + ">";
    std::string line = pc < ch.lines.size() ? "[" + std::to_string(ch.lines[pc].line) + "]" : "";
    char head[64];
    std::snprintf(head, sizeof head, "%6zu  %-7s %-18s ", pc, line.c_str(), name.c_str());
    std::string text = head + operands(ch, funcs, in, skipped);
    text.erase(text.find_last_not_of(' ') + 1);
    out << text << '\n';
}

} // namespace

std::string disassemble(const Chunk& ch, const std::vector<FuncDebug>& funcs) {
    if (funcs.size() != ch.funcs.size())
        return "; the function table does not match the program: " + count(funcs.size(), "name") + " for " +
               count(ch.funcs.size(), "function") + "\n";
    size_t n = ch.code.size();
    // Who owns each address: -1 for the top level, otherwise a function. A body nested in another is compiled after
    // its parent opened, so it has a higher index: going by index, an inner body overwrites the range its parent gave.
    std::vector<int> owner(n, -1);
    // skipped_by[pc] = the function whose body the JUMP at pc leads over, or -1.
    std::vector<int> skipped_by(n, -1);
    for (size_t f = 0; f < ch.funcs.size(); ++f) {
        CodeAddr begin = ch.funcs[f].addr, end = std::min<CodeAddr>(funcs[f].end, (CodeAddr)n);
        for (CodeAddr pc = begin; pc < end; ++pc)
            owner[pc] = (int)f;
        if (begin >= 1 && begin <= n)
            skipped_by[begin - 1] = (int)f;
    }
    // The addresses of each owner, top level first, in one pass over the code.
    std::vector<std::vector<size_t>> by_owner(ch.funcs.size() + 1);
    for (size_t pc = 0; pc < n; ++pc)
        by_owner[owner[pc] + 1].push_back(pc);

    std::ostringstream out;
    out << "; " << count(n, "instruction") << ", " << count(ch.constants.size(), "constant") << ", "
        << count(ch.funcs.size(), "function") << "\n\n";
    for (int f = -1; f < (int)ch.funcs.size(); ++f) {
        if (f < 0) {
            out << "top level  (" << count(ch.top_reg_count, "register") << ")\n";
        } else {
            const FuncProto& fp = ch.funcs[f];
            out << "\nfunction " << f << " " << funcs[f].name << "  (" << count(fp.n_fixed, "parameter")
                << (fp.variadic ? " + ..." : "") << ", " << count(fp.reg_count, "register") << ", "
                << count(fp.upvals.size(), "upvalue") << (fp.is_static ? ", static" : "") << ")\n";
        }
        for (size_t pc : by_owner[f + 1])
            instruction_line(out, ch, funcs, pc, skipped_by[pc]);
    }
    return out.str();
}

std::string opcode_names() {
    std::string out;
    for (const OpInfo& op : k_ops)
        out += std::string(op.name) + "\n";
    return out;
}
