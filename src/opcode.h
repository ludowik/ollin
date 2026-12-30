#pragma once
#include <cassert>
#include <cstdint>

// Fixed-size instruction format, in THREE forms (64-bit word, 16 bits per field).
// Format ABC:  [OP][A][B][C]   3-address ops
// Format ABx:  [OP][A][ Bx ]   register + index or address, Bx spanning B and C
// Format Bx:   [OP][0][ Bx ]   unconditional jump
//
// The widths below are the ONE place that says how wide a field is: the packing, the accessors,
// the bounds and their error messages are all derived from them. No emitter carries a width of
// its own, so making an operand wider is a change to these lines alone — and the static_assert
// refuses a set that does not fill the word.

using Instr = uint64_t;

constexpr unsigned k_op_bits = 16;
constexpr unsigned k_field_bits = 16;            // A, B and C
constexpr unsigned k_bx_bits = 2 * k_field_bits; // Bx spans B and C
static_assert(k_op_bits + 3 * k_field_bits == 8 * sizeof(Instr), "the three fields must fill the word");

// The type of a field READ from an instruction. Named per role, so that widening a role is one
// line here rather than a hunt through the engine for the sites that happen to hold it.
using OpByte = uint16_t; // the opcode itself, and the underlying type of enum class Op
using Field = uint16_t;  // a register index, a small count, a mode
using Wide = uint32_t;   // Bx: a constant, an identifier, a function, a code address
static_assert(8 * sizeof(OpByte) >= k_op_bits, "OpByte must hold an opcode");
static_assert(8 * sizeof(Field) >= k_field_bits, "Field must hold a field");
static_assert(8 * sizeof(Wide) >= k_bx_bits, "Wide must hold a Bx");

// The four ROLES an operand plays, named so that a declaration says what it holds rather than how
// wide it is today. Widening a role is then a single line, and every site that carries it follows.
using RegIdx = Field;  // a register of the current frame
using FuncIdx = Field; // a function of the chunk, as CALL_FUNC names it
using PoolIdx = Wide;  // an index into a chunk pool: constants, identifiers, defaults, tables
using CodeAddr = Wide; // an instruction address, which is what a jump carries

constexpr uint64_t k_op_max = (uint64_t(1) << k_op_bits) - 1;
constexpr uint64_t k_field_max = (uint64_t(1) << k_field_bits) - 1;
constexpr uint64_t k_bx_max = (uint64_t(1) << k_bx_bits) - 1;

// The engine's five ceilings, each the largest value the field that carries it can hold. Spelled
// here so that the guard and its error message read the same number, and so that a program
// meeting one of them is refused rather than silently truncated. Every guard has the same shape,
// `count >= ceiling`, so that the message names exactly what is allowed.
constexpr uint64_t k_max_reg = k_field_max;   // registers per frame (A, B, C name one)
constexpr uint64_t k_max_upval = k_field_max; // upvalues captured by one function (GET_UPVAL)
constexpr uint64_t k_max_pool = k_bx_max;     // constants, identifiers, switch tables, defaults
// The callee of a CALL_FUNC is named in ONE field, not in a Bx — hence the tightest ceiling of
// the set, and the only one that is a property of a single opcode rather than of the format.
constexpr uint64_t k_max_func = k_field_max;
constexpr uint64_t k_max_code = k_bx_max; // instructions in a program (a jump target is Bx)

// THE list of opcodes, in their numbering order. The enum below, the dispatch table of the VM and the names of the
// disassembler are all generated from it, so none of them can fall out of step with the others — the dispatch table
// used to be a second list, kept in the same order by hand. X(name, form): the form says how the disassembler reads
// the operands (see disasm.cpp); it does not change the encoding, which is ABC, ABx or Bx as the opcode's comment says.
// ⚠ A comment here must be a /* */ one: a // comment would swallow the line continuation that follows it.
#ifdef OLLIN_DEBUGGER
#define OLLIN_DEBUG_OPCODE(X) X(DEBUG, BX)  /* a statement starts, the marker Bx: the program may stop there (debugger.h) */
#else
#define OLLIN_DEBUG_OPCODE(X)
#endif
#define OLLIN_OPCODES(X) \
    X(LOAD_K, ABX_K)             /* R[A] = K[Bx] */ \
    X(LOAD_NIL, A)               /* R[A] = nil */ \
    X(MOVE, AB)                  /* R[A] = R[B] */ \
    X(LOAD_GLOBAL, ABX_ID)       /* R[A] = G[Bx] */ \
    X(STORE_GLOBAL, ABX_ID)      /* G[Bx] = R[A] */ \
    X(ADD, ABC)                  /* R[A] = R[B] op R[C], for the seven arithmetic operators */ \
    X(SUB, ABC) \
    X(MUL, ABC) \
    X(DIV, ABC) \
    X(MOD, ABC) \
    X(IDIV, ABC) \
    X(POW, ABC) \
    X(NEGATE, AB)                /* R[A] = op R[B] */ \
    X(NOT, AB) \
    X(AND, ABC)                  /* emitted by chained comparisons only: `and`/`or` are jumps */ \
    X(EQ, ABC)                   /* R[A] = R[B] cmp R[C], a boolean */ \
    X(NEQ, ABC) \
    X(GT, ABC) \
    X(LT, ABC) \
    X(GE, ABC) \
    X(LE, ABC) \
    X(JUMP, BX_JUMP)             /* ip = Bx */ \
    X(JUMP_IF_FALSE, ABX_JUMP)   /* if R[A] is nil or false, ip = Bx: the operand of `and`, `or`, `f?()` */ \
    X(JUMP_IF_NOT, ABX_JUMP)     /* if not R[A], ip = Bx: a condition, where a number is an error */ \
    X(COND_JUMP, ABX_JUMP)       /* the same, after the comparison that writes R[A]: it takes the jump itself */ \
    X(CALL_FUNC, ABC_FUNC)       /* A = base register, B = function index, C = argc */ \
    X(RETURN, AB)                /* copies R[A..A+B-1] to R[0..B-1], pops the frame */ \
    X(LOAD_VARARGS, AB)          /* R[A..A+B-1] = varargs, B = 0 for all of them */ \
    X(RETURN_V, ABC)             /* returns B explicit values plus the varargs; C = 1: the B values alone */ \
    X(TRY, ABX_JUMP)             /* pushes a handler: catch at Bx, the caught value into R[A] */ \
    X(POP_TRY, NONE) \
    X(THROW, A)                  /* throws R[A] */ \
    X(NEW_MAP, A)                /* R[A] = {} */ \
    X(GET_INDEX, ABC)            /* R[A] = R[B][R[C]] (map: any key, array: 1-based integer) */ \
    X(SET_INDEX, ABC)            /* R[A][R[B]] = R[C] */ \
    X(MAKE_ITER, AB)             /* R[A] = iterator over R[B] */ \
    X(BAND, ABC)                 /* bitwise, on integers */ \
    X(BOR, ABC) \
    X(BXOR, ABC) \
    X(BNOT, AB) \
    X(BLSHIFT, ABC) \
    X(BRSHIFT, ABC) \
    X(NEW_ARRAY, A)              /* R[A] = [] */ \
    X(ARRAY_PUSH, AB)            /* R[A].push(R[B]) */ \
    X(FOR_ITER_NEXT, ABX_JUMP)   /* next gives R[A+1] = key, R[A+2] = value; exhausted: Bx */ \
    X(FOR_ITER_NEXT1, ABX_JUMP)  /* one variable: R[A+1] = value, or a map's key */ \
    X(LOAD_FUNC, ABX_FUNC)       /* R[A] = the function Bx, as a value */ \
    X(CALL_DYN, ABC)             /* A = argument base, B = register of the callee, C = argc */ \
    X(MAKE_CLOSURE, ABX_FUNC)    /* R[A] = a closure of function Bx, capturing its upvalues from the current frame */ \
    X(GET_UPVAL, AB)             /* R[A] = upvalue B */ \
    X(SET_UPVAL, AB)             /* upvalue B = R[A] */ \
    X(NEW_CLASS, ABX_CLASS)      /* Bx = (name constant << 1) | 1 if the parent is in R[A] */ \
    X(CALL_METHOD, ABC)          /* R[A] = method, R[A+1] = receiver and result, C = argc; B = tail: 0, `...`, call */ \
    X(MAKE_RANGE, ABC)           /* R[A] = range R[B]..R[B+1] (step R[B+2]); C = k_range_* */ \
    X(FOR_PREP, ABX_JUMP)        /* R[A..A+2] = i, limit, step; empty loop: Bx; else the body */ \
    X(FOR_LOOP, ABX_JUMP)        /* steps i; another turn jumps to the body at Bx, otherwise falls through */ \
    X(SPREAD_RESULTS, AB)        /* multi-return destructuring: nils R[A+last_results..A+B-1] */ \
    X(CALL_VA, ABC)              /* CALL_DYN with C fixed args + last_results_ more */ \
    X(CALL_VARARGS, ABC)         /* as CALL_DYN, C fixed arguments followed by the current frame's varargs */ \
    X(ARRAY_PUSH_SPREAD, AB)     /* pushes the last_results_ values R[B..] into the array R[A] */ \
    X(ARRAY_PUSH_VARARGS, A)     /* pushes all of the current frame's varargs into the array R[A] */ \
    X(MOVE_RESULTS, AB)          /* copies the last_results_ values from R[B..] to R[A..] */ \
    X(RETURN_SPREAD, AB)         /* returns B explicit values plus last_results_ ones, contiguous at R[A..] */ \
    X(SEAL_ENUM, A)              /* the map in R[A] becomes an enum, every indexed write refused */ \
    X(CLOSE_UPVALS, A)           /* closes the open upvalues whose register is >= A, at the end of a scope */ \
    X(CLEAR_REGS, AB)            /* R[A..A+B-1] = nil, the dead temporaries of an ended statement */ \
    X(LEN, AB)                   /* R[A] = length of R[B], the '#' operator */ \
    X(SWITCH, ABX_SWITCH)        /* jumps through switch_tables[Bx], indexed by the integer in R[A] */ \
    X(ADDK, ABC_K)               /* the right operand is the constant C: no LOAD_K */ \
    X(SUBK, ABC_K) \
    X(MULK, ABC_K) \
    X(MODK, ABC_K) \
    X(EQK, ABC_K) \
    X(NEQK, ABC_K) \
    X(GTK, ABC_K) \
    X(LTK, ABC_K) \
    X(GEK, ABC_K) \
    X(LEK, ABC_K) \
    X(GET_INDEXK, ABC_K)         /* R[A] = R[B][K[C]]: the key is a constant (a field name, a literal index) */ \
    X(SET_INDEXK, ABC_KB)        /* R[A][K[B]] = R[C] */ \
    X(CONCAT, ABC)               /* R[A] = R[B] .. R[B+C-1] joined as text */ \
    OLLIN_DEBUG_OPCODE(X) \
    X(HALT, NONE)

enum class Op : OpByte {
#define OLLIN_OP_ENUM(name, form) name,
    OLLIN_OPCODES(OLLIN_OP_ENUM)
#undef OLLIN_OP_ENUM
};

// The C field of MAKE_RANGE, a bit per fact. Named on BOTH sides: the compiler composed the
// number and the VM took it apart, each with its own literals and a comment for agreement.
constexpr uint64_t k_range_incl_right = 1;
constexpr uint64_t k_range_has_step = 2;

inline Field i_a(Instr i) noexcept {
    return (i >> (2 * k_field_bits)) & k_field_max;
}
inline Field i_b(Instr i) noexcept {
    return (i >> k_field_bits) & k_field_max;
}
inline Field i_c(Instr i) noexcept {
    return i & k_field_max;
}
inline Wide i_bx(Instr i) noexcept {
    return i & k_bx_max;
}
inline OpByte i_op(Instr i) noexcept {
    return (i >> (3 * k_field_bits)) & k_op_max;
}

// The emitters take VALUES, not fields: an operand computed as an int no longer needs a cast at
// every call site, and a cast is exactly what used to truncate an index in silence. The assert
// is the backstop — the real guards are the named ceilings above, checked where the index is
// handed out (Chunk::add_*, the compiler's register count).
inline Instr make_abc(Op op, uint64_t a, uint64_t b, uint64_t c) noexcept {
    assert(a <= k_field_max && b <= k_field_max && c <= k_field_max);
    return ((Instr)op << (3 * k_field_bits)) | ((Instr)a << (2 * k_field_bits)) | ((Instr)b << k_field_bits) | (Instr)c;
}
inline Instr make_abx(Op op, uint64_t a, uint64_t bx) noexcept {
    assert(a <= k_field_max && bx <= k_bx_max);
    return ((Instr)op << (3 * k_field_bits)) | ((Instr)a << (2 * k_field_bits)) | (Instr)bx;
}
inline Instr make_bx(Op op, uint64_t bx) noexcept {
    assert(bx <= k_bx_max);
    return ((Instr)op << (3 * k_field_bits)) | (Instr)bx;
}
