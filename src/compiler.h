#pragma once
#include "ast.h"
#include "chunk.h"
#include "scope_tables.h"
#ifdef OLLIN_DEBUGGER
#include "debug_info.h"
#endif
#include <deque>
#include <functional>
#include <optional>
#include <string>
#include <unordered_map>
#include <vector>

// The value of an expression that is a literal, known without running anything; false for any other.
bool literal_value(const Expr& e, Value& out);

class Compiler : public StmtVisitor, public ExprVisitor {
  public:
    Chunk compile(const Program& program);
    // The name and body end of each function of the last compiled program, indexed like Chunk::funcs, for the
    // disassembler. Kept here and not in the Chunk, which the VM holds: nothing at run time reads them.
    const std::vector<FuncDebug>& func_debug() const {
        return func_debug_;
    }

#ifdef OLLIN_DEBUGGER
    DebugInfo take_debug_info() {
        debug_info_.funcs = func_debug_;
        return std::move(debug_info_);
    }
#endif

  private:
    std::vector<FuncDebug> func_debug_;
#ifdef OLLIN_DEBUGGER
    DebugInfo debug_info_;
#endif
    // The DEBUG instruction before a statement; nothing in the normal engine.
    void emit_marker(const Stmt& s);
    Chunk chunk;
    // One frame per enclosing LOOP a `break` or a `continue` could target, innermost last (a
    // switch opens none). A frame records the try depth where it was opened, and each function
    // owns its own frames, so a break written inside a lambda finds none and is refused instead
    // of jumping into the enclosing function's code.
    struct JumpTargets {
        std::vector<size_t> patches;
        int try_depth = 0; // active try blocks when opened: a jump out of one must pop it
    };
    int try_depth_ = 0; // try bodies being compiled, the catch bodies excluded
    void check_jump_scope(const Stmt& s, const std::vector<JumpTargets>& frames, const char* what);
    void pop_crossed_tries(const JumpTargets& frame);
    int current_line_ = 0;
    int current_file_idx_ = 0;

    // One function being compiled — the MAIN CHUNK included, as the first frame. Everything a
    // function owns while its body is compiled lives here, so resolving a name asks the same
    // question of every level and the function in progress is simply the last frame. The current
    // one used to be kept apart, in members of its own, which is what let a table be copied where
    // a link was needed (see OuterScope, since removed).
    struct FuncFrame {
        // The four scoped name tables, entered and left as ONE scope (src/scope_tables.h).
        // `pending` holds the `var` and `const` locals whose register is reserved but which are
        // NOT declared yet: lexical scope makes them visible only from their own line on. A
        // reference before the declaration therefore does not find them in `regs` and falls
        // through to a global, an upvalue, or an error; they move into `regs` at the VarDeclStmt.
        ScopeTables scopes;
        NameMap<int> upvals; // name → upvalue index in this function's proto
        int proto_idx = -1;  // index in chunk.funcs; -1 = main chunk
        // The try depth on ENTERING this body: a `return` only leaves the try blocks of ITS
        // function, so the count is taken from this floor and not from zero.
        int try_floor = 0;
        // The loops open in THIS function. Held here and not compiler-wide, so a `break` written
        // in a lambda declared inside a loop simply finds no loop — the depth that each frame of
        // patches used to carry, only to be compared with the current one, is gone.
        std::vector<JumpTargets> break_patches, continue_patches;
        // Compiling the body of an `init`: every `return` of a constructor gives the OBJECT,
        // whatever it is written to return, and the compiler is where that is settled — the
        // values are still evaluated for their side effects, then RETURN 0,1 hands back self.
        // Per FRAME, so a lambda written INSIDE a constructor returns its own value.
        bool in_ctor = false;
        // Whether the statements of this body that run once empty their temporaries after
        // themselves (CLEAR_REGS): the top level and any function holding a loop, the frames that
        // can stay alive long enough for a dead temporary to matter.
        bool clear_temps = true;
        // This function's statements, and the variables its closures rebind (computed on first use): an inlined
        // call reads a local argument in place only when no closure rebinds it, as nothing else can change it while
        // the inlined body runs.
        const std::vector<std::unique_ptr<Stmt>>* body = nullptr;
        std::optional<NameSet> closure_writes;
    };
    // A DEQUE, not a vector: a reference to a frame — the scope guard of every block holds one —
    // must survive the push of an inner function's frame, and a vector reallocates.
    std::deque<FuncFrame> fn_stack_{1};
    FuncFrame& fn() {
        return fn_stack_.back();
    }
    ScopeTables& scopes() {
        return fn_stack_.back().scopes;
    }
    int reg_top_ = 0;    // next free register
    int reg_count_ = 0;  // max reg ever used → FuncProto.reg_count
    int locals_top_ = 0; // reg_top_ after pre-scanning locals (temps start here)
    int last_reg_ = -1;  // result register of last compiled expression

    struct FuncInfo {
        FuncIdx func_idx;
        int n_fixed;
        bool variadic;
        bool is_closure = false; // true = may have upvalues, called via LOAD_GLOBAL+CALL_DYN
    };
    NameMap<FuncInfo> func_table;
    NameSet declared_globals_; // the declared globals: the source's, the builtins and the modules
    // Every function of the program's top level, known before anything is compiled: one can be named above its
    // declaration, as it can be called there. Not in declared_globals_, which are the names that can be ASSIGNED.
    NameSet global_funcs_;
    // Enums declared under a plain name, so that visible writes are refused at compile time with a
    // message naming the element. The VM still covers every other path.
    NameSet enum_names_;
    // Enums whose name is declared once and never reassigned: their members have one value for
    // the whole program. The second map holds those values, filled when the declaration is
    // COMPILED, so only code compiled after it folds — a member read before the declaration has
    // run keeps failing as it did.
    NameSet foldable_enums_;
    NameMap<NameMap<Value>> enum_consts_;
    // `Name.MEMBER` of a foldable enum, when the name is not shadowed here: gives its value.
    bool fold_enum_member(const Expr& e, Value& out);
    // The number a `const` name stands for here, or null. Captures nothing.
    const Value* known_const(const std::string& name) const;
    // The same for a constant of an enclosing function only: one declared here is in a register already.
    const Value* outer_const(const std::string& name) const;
    // A value known at compile time: a literal, such an enum member, or such a constant.
    bool const_value(const Expr& e, Value& out);
    // True when `right` can be read from the pool: `op` then becomes its K form and `index` the constant's.
    // Neither is touched otherwise.
    bool const_operand(Op& op, const Expr& right, PoolIdx& index);
    // Name of the parent of the class whose method is being compiled; empty outside a class, or for
    // a class with no parent. 'super' resolves through THIS lexical class and not through self's
    // dynamic class, which would recurse forever in a hierarchy of three levels or more.
    std::string current_class_parent_;

    // Inside a function body, as opposed to the main chunk — which is the first frame, so any
    // other frame is a function. There used to be a member holding the name for this one
    // question, kept non-empty by passing "<lambda>" for a body that has no name.
    bool in_function() const {
        return fn_stack_.size() > 1;
    }

    // Opens a function body: pushes its frame, and puts back the REGISTER counters on the way
    // out. Those three stay members rather than frame fields because nearly every line of the
    // compiler reads or writes them, and reaching them through the stack would put a dereference
    // on the hottest path for no gain — everything else a body owns lives in the frame.
    struct FuncScope {
        Compiler& c;
        int top, count, locals;
        explicit FuncScope(Compiler& comp);
        ~FuncScope();
    };

    // Compiles a function body into a fresh FuncProto and returns its index. `with_self` puts
    // self in R[0] (an instance method), and on_registered runs once the proto exists but
    // BEFORE the body — which is what lets a top-level function be recursive.
    FuncIdx compile_func_body(const std::string& name, const std::vector<std::string>& params,
                              const std::vector<std::unique_ptr<Expr>>& defaults,
                              const std::vector<std::unique_ptr<Stmt>>& body, bool variadic, bool is_static,
                              bool with_self, SourceLoc defaults_loc,
                              const std::function<void(FuncIdx)>& on_registered = {});

    // What a name stands for where it is written: a local of this function (`index` is its register), a variable of an
    // enclosing one (its upvalue), and only then something of the top level, function or global. This order is written
    // in resolve_name and nowhere else: whatever reads, writes or calls a name asks it.
    struct NameRef {
        enum Kind { Local, Upvalue, Global } kind;
        int index;
    };
    NameRef resolve_name(const std::string& name);
    // The same for an assignment, which refuses a name that nobody declared.
    NameRef resolve_target(const std::string& name, const Stmt& at);
    void load_name(const NameRef& ref, const std::string& name, int reg);
    void store_name(const NameRef& ref, const std::string& name, int src);
    int resolve_upvalue(const std::string& name);
    int resolve_upval_from(int scope_idx, const std::string& name);
    int capture_upval_chain(int scope_idx, bool is_local, int idx, const std::string& name);
    FuncIdx compile_method_func(const std::string& class_name, const FuncDeclStmt& s);
    // A switch compiles to an indexed jump when every case value is an integer known at compile
    // time; otherwise to the comparison chain, which stays the general path.
    bool switch_table_values(const SwitchStmt& s, std::vector<std::vector<int64_t>>& out, int64_t& lo, int64_t& hi);
    void compile_iterator_loop(const Expr& src, const std::string& var1, const std::string& var2,
                               const std::vector<std::unique_ptr<Stmt>>& body);
    // Fast path for the numeric for: a range literal inclusive on both bounds, one variable.
    void compile_numeric_for(const RangeExpr& r, const std::string& var1,
                             const std::vector<std::unique_ptr<Stmt>>& body);

    // reg_count_ is the HIGH-WATER MARK of reg_top_: it is what FuncProto.reg_count commits to,
    // and what bounds a builtin's result slots (CallCtx::result_cap). Every
    // site that moves reg_top_ must raise it, so the rule lives here instead of in the fifty
    // copies of `if (reg_top_ > reg_count_)` it used to be written as — one forgotten copy
    // under-reports reg_count and lets a builtin write outside its frame.
    void bump_reg_count() {
        if (reg_top_ > reg_count_)
            reg_count_ = reg_top_;
    }
    // The same ceiling, once. Both the top-level body and a function body publish reg_count into
    // one instruction field, and the two guards were the same three lines with one word changed.
    void check_reg_count(const char* what) {
        if ((uint64_t)reg_count_ > k_max_reg)
            throw std::runtime_error(sloc().str(chunk.source_files) + std::string(": ") + what +
                                     " uses more than " + std::to_string(k_max_reg) + " registers");
    }
    // Registers WRITTEN without being owned as temporaries — the targets of a multi-return
    // destructuring — must count towards reg_count without moving the top of the work area.
    void keep_regs_counted(int top) {
        if (top > reg_count_)
            reg_count_ = top;
    }
    void reserve_regs_to(int top) {
        reg_top_ = top;
        bump_reg_count();
    }
    int alloc_reg() {
        int r = reg_top_++;
        bump_reg_count();
        return r;
    }
    // n consecutive registers, the base returned.
    int alloc_regs(int n) {
        int base = reg_top_;
        reg_top_ += n;
        bump_reg_count();
        return base;
    }

    // Records the current source line for runtime diagnostics, replacing the
    // `if (line > 0) { current_line_ = line; chunk.set_line(line); }` prologue that used to be
    // duplicated in every visit().
    void note_line(int line, int fi = -1) {
        if (line > 0) {
            current_line_ = line;
            if (fi >= 0)
                current_file_idx_ = fi;
            chunk.set_line(line, current_file_idx_);
        }
    }

    SourceLoc sloc() const {
        return {(uint16_t)current_file_idx_, (uint16_t)current_line_};
    }

    // "file:line" for a diagnostic, falling back on the last line seen when the node carries
    // none — a node the PARSER generated (an import's alias map, say) has no line of its own.
    std::string where(int line, int file_idx) const {
        return SourceLoc{(uint16_t)file_idx, (uint16_t)(line > 0 ? line : current_line_)}.str(chunk.source_files);
    }
    std::string where(const Stmt& s) const {
        return where(s.line, s.file_idx);
    }

    // Compiles e so its value ends up in `dest`. `dest_at_top` says dest is the TOP of the
    // scratch area — the argument slots of a call, the values of a return — which lets a node
    // that allocates its own register land on dest itself instead of being copied there.
    void compile_into(const Expr& e, int dest, bool dest_at_top = false);
    int operand_reg(const Expr& e);
    // One piece of a CONCAT: an expression to compile, or a literal text.
    struct ConcatPiece {
        const Expr* expr;
        const std::string* literal;
    };
    bool concat_chain(const BinaryExpr& e, std::vector<ConcatPiece>& pieces);
    void emit_concat(const std::vector<ConcatPiece>& pieces, int dest);
    int compile_concat(const std::vector<ConcatPiece>& pieces);
    bool const_key(const Expr& e, PoolIdx& index);
    // The emit_* forms write R[dest]; dest < 0 allocates it once the operands are evaluated (the visit path), a given dest
    // is compile_into's. A given dest may be an operand (`a = a - b`, `o = o.next`): every one of these instructions
    // reads its operands before it writes.
    int dest_or_alloc(int dest) {
        return dest < 0 ? alloc_reg() : dest;
    }
    void emit_index(const IndexExpr& e, int dest);
    void emit_binary(const BinaryExpr& e, int dest);
    void emit_if_value(const IfExpr& e, int dest, bool dest_at_top);
    void compile_condition(const Expr& cond, std::vector<size_t>& false_jumps, Op test = Op::JUMP_IF_NOT);
    void emit_unary(const UnaryExpr& e, int dest);
    void emit_get_member(int dest, int obj_r, const std::string& name);
    // `count` < 0 means the whole list: a call with a spread last argument compiles only the
    // fixed ones through here.
    void compile_consecutive(int base, const std::vector<std::unique_ptr<Expr>>& exprs, int count = -1);
    // Lays a multi-value TAIL — the last argument of a call, `...` or a call itself — at `dest`,
    // and says which of the two it was. Both expanding call paths need exactly this: the plain one
    // (emit_spread_call) and the method one (visit(MethodCallExpr)), which differ only in the
    // opcode they then emit. Written twice, the rule "if the tail spread elsewhere, recompose it
    // at dest" would have to be corrected twice.
    bool emit_multi_tail(const std::vector<std::unique_ptr<Expr>>& args, int dest);
    // Strict lexical scope: saves scopes().regs, reg_top_ and locals_top_, allocates the locals
    // declared in body without descending into sub-blocks, compiles, then restores. The registers
    // stay reserved when the body contains closures.
    // `pre_bound` names a variable already living in `pre_bound_reg` — the catch variable, the
    // only case — so it keeps that register instead of being given a fresh one.
    void compile_block(const std::vector<std::unique_ptr<Stmt>>& body, const std::string& pre_bound = "",
                       int pre_bound_reg = 0);
    void compile_stmt(const Stmt& s);
    // A sequence of statements, each one's temporaries freed after it — EXCEPT when it carries a
    // function, whose captured registers must stay reserved.
    void compile_stmt_seq(const std::vector<std::unique_ptr<Stmt>>& body);
    // "does this body carry a function?", MEMOIZED by the address of the body. The walk is
    // recursive, and the same body is asked three to four times per enclosing construct
    // (compile_block, the closing of a scope, keep_captured_regs, the alias test), so the cost
    // was proportional to the nesting depth. The key is only valid for one compilation, hence a
    // member and not a static.
    void close_upvals_from(int base);
    bool body_carries_func(const std::vector<std::unique_ptr<Stmt>>& body);
    // The same question about ONE statement: its own function or lambda, then its sub-bodies through
    // the memoized body_carries_func (compile_block has already asked it of most of them).
    bool stmt_carries_func(const Stmt& s);
    bool may_capture(const std::vector<std::unique_ptr<Stmt>>& body) const;

    // INLINING. A top-level function declared once, whose body is a single `return <expr>` with no default, no `...`,
    // no lambda and no multi-value result, is compiled IN PLACE at each call that passes exactly its parameters (see
    // emit_inline): a call costs some 200 instructions more than the expression it carries (bench/opcost.sh). The
    // body's other names (`free`) must mean at the call site what they meant in the function, the globals: a call
    // where one of them, or the function's own name, is bound to a local or an upvalue stays a call.
    struct InlineFn {
        const FuncDeclStmt* decl;
        const ReturnStmt* ret;
        NameSet free;
    };
    NameMap<InlineFn> inlinable_;
    std::vector<const InlineFn*> inlining_; // the bodies being inlined, innermost last: no recursion, bounded depth
    void collect_inlinable(const std::vector<const FuncDeclStmt*>& candidates, const NameMap<int>& decls);
    bool bound_at_site(const std::string& name) const;
    const InlineFn* inline_target(const CallExpr& e) const;
    void emit_inline(const CallExpr& e, const InlineFn& f, int dest);
    void collect_closure_writes(const std::vector<std::unique_ptr<Stmt>>& body, NameSet& out, bool inside);
    const NameSet& closure_writes();
    bool is_multi_value_call(const Expr* e) const;
    bool is_multi_value_expr(const Expr* e) const;
    int keep_captured_regs(const std::vector<std::unique_ptr<Stmt>>& body, int loop_vars_top, int recycled_top,
                           int reg_top_after_body);
    std::unordered_map<const void*, bool> has_func_cache_;

    // Reserves a register for every pre-scanned local. Functions are bound in scopes().regs straight
    // away, for recursion and forward references, while var and const are deferred in
    // scopes().pending for lexical scope. `skip` holds the names from the CURRENT scope's prologue
    // (parameters, self, the catch variable), left as they are. A name inherited from an enclosing
    // scope is NOT in skip, so it gets a fresh register and shadows the outer one.
    void bind_scan_locals(const std::vector<std::string>& names, const NameSet& funcs, const NameSet& skip = {});

    // Compiles a call whose LAST argument is multi-valued, either `...` or a call: the callee sits
    // below the argument block, then the fixed arguments, then the expansion — emitting CALL_VARARGS
    // for `...` and CALL_VA for a call. emit_callee(reg) places the callable, and the result comes
    // back through last_reg_ = call_base.
    void emit_spread_call(const std::vector<std::unique_ptr<Expr>>& args, const std::function<void(int)>& emit_callee);
    // `f?(args)`: the callee is placed FIRST so it can be tested, then the arguments — which a
    // missing callee therefore never evaluates. Shared by the named and the expression forms,
    // which differed only in how emit_callee(reg) puts the callable there.
    void emit_optional_call(const std::vector<std::unique_ptr<Expr>>& args,
                            const std::function<void(int)>& emit_callee);

    // StmtVisitor
    void visit(const VarDeclStmt&) override;
    void visit(const WhileStmt&) override;
    void visit(const IfStmt&) override;
    void visit(const BreakStmt&) override;
    void visit(const ContinueStmt&) override;
    void visit(const AssignStmt&) override;
    void visit(const ExprStmt&) override;
    void visit(const ThrowStmt&) override;
    void visit(const TryCatchStmt&) override;
    void visit(const FuncDeclStmt&) override;
    void visit(const ReturnStmt&) override;
    void emit_return(int a, int n);
    void emit_implicit_return(bool ends_with_return);

    void visit(const ForIterStmt&) override;
    void visit(const BlockStmt&) override;
    void visit(const ClassDeclStmt&) override;
    void visit(const EnumDeclStmt&) override;
    void visit(const SwitchStmt&) override;
    void visit(const DoStmt&) override;

    // The container of an indexed write, in a register.
    int emit_container(const Expr& obj, const Stmt& at);
    int named_container(const std::string& name, const Stmt& at);

    // Refuses a write to an enum, detected at compile time so the message can name the enumeration
    // and the element. An empty `field` means the key is not a literal.
    void reject_enum_write(const std::string& obj_name, const Expr* obj_expr, const std::string& field, int line,
                           int file_idx);

    // ExprVisitor
    void visit(const BoolExpr&) override;
    void visit(const NumberExpr&) override;
    void visit(const StringExpr&) override;
    void visit(const VarExpr&) override;
    void visit(const BinaryExpr&) override;
    void visit(const CallExpr&) override;
    void visit(const UnaryExpr&) override;
    void visit(const VarArgExpr&) override;
    void visit(const NilExpr&) override;
    void visit(const MapExpr&) override;
    void visit(const IndexExpr&) override;
    void visit(const ArrayExpr&) override;
    void visit(const ExprCallExpr&) override;
    void visit(const MethodCallExpr&) override;
    void visit(const RangeExpr&) override;
    void visit(const FuncExpr&) override;
    void visit(const ChainedCompareExpr&) override;
    void visit(const InterpExpr&) override;
    void visit(const IfExpr&) override;

    // StmtVisitor (map)
    void visit(const IndexAssignStmt&) override;
    void visit(const MultiAssignStmt&) override;
};
