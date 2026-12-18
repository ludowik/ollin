#pragma once
#include "chunk.h"
#include <string>
#include <vector>

// The bytecode of a compiled program, as text: the top level first, then every function, each instruction with its
// address, its source line, its operands and what a constant, a global, a function or a jump target stands for. The
// output of `ollin --dump`, the tool that shows what the compiler made of a script. `funcs` is Compiler::func_debug.
std::string disassemble(const Chunk& chunk, const std::vector<FuncDebug>& funcs);

// The name of every opcode, one per line, in the order of the OLLIN_OPCODES list: `ollin --opcodes`.
std::string opcode_names();
