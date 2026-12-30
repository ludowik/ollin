#include "compiler.h"
#include "modules/modules.h"
#include <algorithm>
#include <stdexcept>

Compiler::NameRef Compiler::resolve_name(const std::string& name) {
    if (const int* reg = scopes().regs.find(name))
        return {NameRef::Local, *reg};
    int uv = resolve_upvalue(name);
    if (uv >= 0)
        return {NameRef::Upvalue, uv};
    return {NameRef::Global, -1};
}

void Compiler::load_name(const NameRef& ref, const std::string& name, int reg) {
    if (ref.kind == NameRef::Upvalue)
        chunk.emit(make_abc(Op::GET_UPVAL, reg, ref.index, 0));
    else if (ref.kind == NameRef::Global)
        chunk.emit(make_abx(Op::LOAD_GLOBAL, reg, chunk.add_identifier(name)));
    else if (ref.index != reg)
        chunk.emit(make_abc(Op::MOVE, reg, ref.index, 0));
}

void Compiler::store_name(const NameRef& ref, const std::string& name, int src) {
    if (ref.kind == NameRef::Upvalue)
        chunk.emit(make_abc(Op::SET_UPVAL, src, ref.index, 0));
    else if (ref.kind == NameRef::Global)
        chunk.emit(make_abx(Op::STORE_GLOBAL, src, chunk.add_identifier(name)));
    else if (ref.index != src)
        chunk.emit(make_abc(Op::MOVE, ref.index, src, 0));
}

Compiler::NameRef Compiler::resolve_target(const std::string& name, const Stmt& at) {
    NameRef ref = resolve_name(name);
    if (ref.kind == NameRef::Global && !declared_globals_.count(name))
        throw std::runtime_error(where(at) + ": undeclared variable '" + name + "' (use 'var' or 'global')");
    return ref;
}

int Compiler::resolve_upvalue(const std::string& name) {
    const NameMap<int>& uvs = fn().upvals;
    auto it = uvs.find(name);
    if (it != uvs.end())
        return it->second;
    if (fn_stack_.size() < 2)
        return -1; // the main chunk encloses nothing
    return resolve_upval_from((int)fn_stack_.size() - 2, name);
}

// Looks for `name` in the function at `fn_idx` and, failing that, further out. Found, it is
// captured down the chain of functions between that one and the one being compiled.
int Compiler::resolve_upval_from(int fn_idx, const std::string& name) {
    FuncFrame& fn = fn_stack_[fn_idx];
    if (const int* reg = fn.scopes.regs.find(name))
        return capture_upval_chain(fn_idx, true, *reg, name);
    auto uv_it = fn.upvals.find(name);
    if (uv_it != fn.upvals.end())
        return capture_upval_chain(fn_idx, false, uv_it->second, name);
    if (fn_idx == 0)
        return -1;
    int outer_uv = resolve_upval_from(fn_idx - 1, name);
    if (outer_uv < 0)
        return -1;
    return capture_upval_chain(fn_idx, false, outer_uv, name);
}

// Gives every function between `fn_idx` and the one being compiled an upvalue for `name`, each
// pointing at the one just outside it, and returns the index in the innermost. The function being
// compiled is the LAST frame, so it is one turn of this loop and no longer a case apart.
int Compiler::capture_upval_chain(int fn_idx, bool is_local, int idx, const std::string& name) {
    bool cur_is_local = is_local;
    int cur_idx = idx;

    for (int i = fn_idx + 1; i < (int)fn_stack_.size(); i++) {
        FuncFrame& fn = fn_stack_[i];
        auto it = fn.upvals.find(name);
        if (it != fn.upvals.end()) {
            cur_idx = it->second;
            cur_is_local = false;
            continue;
        }
        // Only frame 0 is the main chunk and the loop starts above it, so every frame here has
        // its proto — set before its body is compiled. Said out loud rather than skipped in
        // silence, which would hide a sequencing mistake instead of showing it.
        if (fn.proto_idx < 0)
            throw std::runtime_error("internal: capturing an upvalue into the main chunk");
        int uv_i = (int)chunk.funcs[fn.proto_idx].upvals.size();
        if ((uint64_t)uv_i >= k_max_upval)
            throw std::runtime_error("function captures more than " + std::to_string(k_max_upval) + " upvalues");
        chunk.funcs[fn.proto_idx].upvals.push_back({cur_is_local, (Field)cur_idx});
        fn.upvals[name] = uv_i;
        cur_idx = uv_i;
        cur_is_local = false;
    }
    return cur_idx;
}

// The negation of a numeric LITERAL is a constant: `-1` used to cost a LOAD_K plus a NEGATE at
// every execution. Integer wrap-around is the same as the VM's, so -(INT64_MIN) is unchanged.
static bool negated_literal(const UnaryExpr& e, Value& out) {
    if (e.op != '-')
        return false;
    auto* n = dynamic_cast<const NumberExpr*>(e.operand.get());
    if (!n)
        return false;
    out = n->is_integer ? Value(wrap_sub(0, n->ival)) : num_value(-n->value);
    return true;
}

// The value of an expression that IS a literal, hence known at compile time. The single place
// where a literal becomes a Value: written out again elsewhere, the two copies drifted.
bool literal_value(const Expr& e, Value& out) {
    if (auto* n = dynamic_cast<const NumberExpr*>(&e)) {
        out = n->is_integer ? Value(n->ival) : num_value(n->value);
        return true;
    }
    if (auto* s = dynamic_cast<const StringExpr*>(&e)) {
        out = Value(s->value);
        return true;
    }
    if (auto* b = dynamic_cast<const BoolExpr*>(&e)) {
        out = Value::make_bool(b->value);
        return true;
    }
    if (dynamic_cast<const NilExpr*>(&e)) {
        out = Value{};
        return true;
    }
    if (auto* u = dynamic_cast<const UnaryExpr*>(&e))
        return negated_literal(*u, out);
    return false;
}

static Value eval_constant(const Expr& e, const std::vector<std::string>& files, SourceLoc fallback = {}) {
    Value v;
    if (literal_value(e, v))
        return v;
    SourceLoc loc = (e.line > 0) ? e.sloc() : fallback;
    throw std::runtime_error(loc.str(files) + ": default values must be literal constants (not a runtime expression)");
}

static Op token_to_op(TokenType op) {
    switch (op) {
    case TokenType::PLUS_EQUAL:
        return Op::ADD;
    case TokenType::MINUS_EQUAL:
        return Op::SUB;
    case TokenType::STAR_EQUAL:
        return Op::MUL;
    case TokenType::SLASH_EQUAL:
        return Op::DIV;
    case TokenType::PERCENT_EQUAL:
        return Op::MOD;
    default:
        throw std::runtime_error("unknown compound index assign op");
    }
}

// Opcode of a NON short-circuit binary operator (arithmetic, comparison, bitwise). '&' and '|'
// (and/or) are excluded: they compile to short-circuit jumps (JUMP_IF_FALSE), never through this
// opcode. Shared by visit(BinaryExpr) and compile_into so the switch is not duplicated.
static Op binary_arith_opcode(char op) {
    switch (op) {
    case '+':
        return Op::ADD;
    case '-':
        return Op::SUB;
    case '*':
        return Op::MUL;
    case '/':
        return Op::DIV;
    case 'q':
        return Op::IDIV;
    case 'p':
        return Op::POW;
    case '%':
        return Op::MOD;
    case '>':
        return Op::GT;
    case '<':
        return Op::LT;
    case 'G':
        return Op::GE;
    case 'L':
        return Op::LE;
    case 'N':
        return Op::NEQ;
    case '=':
        return Op::EQ;
    case 'o':
        return Op::BOR;
    case 'b':
        return Op::BAND;
    case 'x':
        return Op::BXOR;
    case 'l':
        return Op::BLSHIFT;
    case 'r':
        return Op::BRSHIFT;
    default:
        throw std::runtime_error(std::string("unknown binary op: ") + op);
    }
}

static Op unary_opcode(char op) {
    switch (op) {
    case '-':
        return Op::NEGATE;
    case '!':
        return Op::NOT;
    case '~':
        return Op::BNOT;
    case '#':
        return Op::LEN;
    default:
        throw std::runtime_error(std::string("unknown unary op: ") + op);
    }
}

// `init` is the constructor. The name lives HERE and nowhere else in the compiler: it was
// written out both to recognise a constructor and to refuse `static init`, two sites a rename
// would have had to keep in step.
static bool is_ctor_name(const std::string& name) {
    return name == "init";
}

// Implicit void epilogue of a function or method. Omitted when the body's LAST STATEMENT is a `return`
// that compiled to a RETURN or RETURN_V: it returns unconditionally, so one more would be unreachable.
// The last INSTRUCTION being a RETURN is not enough: in `if c then return 1 end` it belongs to the
// branch, and the jump that skips the branch lands right after it — on the epilogue, which then must
// exist, or the function falls off its end into whatever the chunk holds next. This does NOT cover an
// explicit valueless `return`, which is always emitted.
void Compiler::emit_implicit_return(bool ends_with_return) {
    if (ends_with_return && !chunk.code.empty()) {
        Op last = (Op)i_op(chunk.code.back());
        if (last == Op::RETURN || last == Op::RETURN_V)
            return;
    }
    // A constructor falling off its end gives the object, exactly as an explicit `return` in it
    // does: self sits in R[0].
    emit_return(0, fn().in_ctor ? 1 : 0);
}

// A variadic frame starts ABOVE the arguments it was called with, its varargs staying below it (VM::push_frame):
// its results go back down to where the call began, which RETURN_V does and RETURN does not. C = 1 says that no
// vararg is appended. Every other function keeps RETURN, the hot path.
void Compiler::emit_return(int a, int n) {
    if (in_function() && chunk.funcs[fn().proto_idx].variadic)
        chunk.emit(make_abc(Op::RETURN_V, a, n, 1));
    else
        chunk.emit(make_abc(Op::RETURN, a, n, 0));
}

// collect_funcs=true inside function bodies (nested FuncDecls need a local register)
// collect_funcs=false at top level (top-level funcs are accessed via func_table)
struct CollectLocalsVisitor : StmtQuery {
    std::vector<std::string>& out;
    NameSet& seen;
    bool collect_funcs;
    const std::vector<std::string>& files;
    NameSet* funcs;                // the names of the local functions, bound straight away, when asked for
    NameMap<std::string> alias_of; // an import alias → the module it names

    CollectLocalsVisitor(std::vector<std::string>& out, NameSet& seen, bool collect_funcs,
                         const std::vector<std::string>& files, NameSet* funcs)
        : out(out), seen(seen), collect_funcs(collect_funcs), files(files), funcs(funcs) {
    }

    void visit(const VarDeclStmt& s) override {
        if (!s.is_global) { // 'global' goes to the globals table, with no register;
                            // 'constant' is an ordinary local, immutable at compile time
            for (auto& n : s.names) {
                if (!seen.insert(n).second) {
                    // A second alias for the SAME module is not a redeclaration: a flat import
                    // copies a module's statements into the importer's scope, so two modules
                    // sharing one library under one alias both declare it here. The declaration
                    // is dropped (the compiler makes it a no-op too, keeping the map filled).
                    if (!s.import_alias_of.empty()) {
                        auto it = alias_of.find(n);
                        if (it != alias_of.end() && it->second == s.import_alias_of)
                            continue;
                        throw std::runtime_error(s.sloc().str(files) + ": cannot import '" + s.import_alias_of +
                                                 "' as '" + n + "' here: " +
                                                 (it != alias_of.end() ? "'" + it->second + "' is already imported"
                                                                       : "a variable is already declared") +
                                                 " under that name in this scope");
                    }
                    throw std::runtime_error(s.sloc().str(files) + ": local variable '" + n +
                                             "' already declared in this scope");
                }
                if (!s.import_alias_of.empty())
                    alias_of.emplace(n, s.import_alias_of);
                out.push_back(n);
            }
        }
    }
    void visit(const FuncDeclStmt& s) override {
        // Do not descend into the body: a function's locals live in its own scope.
        if (collect_funcs && seen.insert(s.name).second) {
            out.push_back(s.name);
            if (funcs)
                funcs->insert(s.name);
        }
    }
    // User blocks have strict lexical scope, so we do not descend: each block's locals are
    // collected separately in compile_block.
    void visit(const ForIterStmt&) override {
    }
    void visit(const WhileStmt&) override {
    }
    void visit(const IfStmt&) override {
    }
    void visit(const TryCatchStmt&) override {
    }
    void visit(const DoStmt&) override {
    }
    void visit(const SwitchStmt&) override {
    }
    // A BlockStmt is an internal container (import) with no scope of its own, so descend.
    void visit(const BlockStmt& s) override {
        run(s.stmts);
    }
};

static void collect_locals(const std::vector<std::unique_ptr<Stmt>>& stmts, std::vector<std::string>& out,
                           const std::vector<std::string>& files, bool collect_funcs = true, NameSet* funcs = nullptr) {
    NameSet seen(out.begin(), out.end());
    CollectLocalsVisitor v(out, seen, collect_funcs, files, funcs);
    v.run(stmts);
}

// What the pre-scan learns besides the globals: what decides whether an enum's members may be folded into constants,
// and whether a function may be inlined. How many times each name is DECLARED anywhere (twice means no single value),
// which names are ASSIGNED anywhere (`RgCol = 5` is legal, the freeze holding the CONTENT and not the name), and which
// declarations are CERTAIN to run — the program's top level, an import's flattened BlockStmt included. All are
// collected by one walk.
struct PreScan {
    NameMap<int> decls;
    NameSet assigned;
    NameSet certain_enums;
    std::vector<const FuncDeclStmt*> certain_funcs;
};

// Globals declared with 'global' are visible everywhere, wherever the declaration sits, so
// they are all collected before compilation — including those nested inside functions.
struct CollectGlobalsVisitor : StmtQuery {
    NameSet& out;
    NameSet& enums;
    const std::vector<std::string>& files;
    PreScan& scan;
    bool cur_certain = true; // set by walk() for the statement being visited

    CollectGlobalsVisitor(NameSet& out, NameSet& enums, const std::vector<std::string>& files, PreScan& scan)
        : out(out), enums(enums), files(files), scan(scan) {
    }

    void visit(const VarDeclStmt& s) override {
        scan.assigned.insert(s.names.begin(), s.names.end()); // a local of the same name shadows the enum
        collect_declared(s);
    }

    // The tree's topology is declared by the nodes themselves (Stmt::for_each_body, ast.h)
    // rather than re-enumerated here, so a new statement with a body is walked without touching
    // this visitor. The `visit` methods below only COLLECT.
    // `certain` says the statements are reached unconditionally. Only a BlockStmt — the container
    // an import is flattened into — keeps that property for its own body; a function body or an
    // `if` branch may never run.
    void walk(const std::vector<std::unique_ptr<Stmt>>& stmts, bool certain_here = true) {
        std::vector<std::string> names;
        for (auto& s : stmts) {
            cur_certain = certain_here;
            names.clear();
            s->exported_names(names);
            for (auto& n : names)
                ++scan.decls[n];
            names.clear();
            s->written_names(names);
            scan.assigned.insert(names.begin(), names.end());
            s->accept(*this);
            bool sub_certain = certain_here && dynamic_cast<const BlockStmt*>(s.get()) != nullptr;
            s->for_each_body(
                [this, sub_certain](const std::vector<std::unique_ptr<Stmt>>& sub) { walk(sub, sub_certain); });
        }
    }

    void collect_declared(const VarDeclStmt& s) {
        if (s.is_global) {
            for (auto& n : s.names) {
                if (!out.insert(n).second) {
                    throw std::runtime_error(s.sloc().str(files) + ": global variable '" + n + "' already declared");
                }
            }
        }
    }
    void visit(const EnumDeclStmt& s) override {
        if (!s.obj_expr) {
            out.insert(s.name); // an enum under a bare name is a global, like a class
            enums.insert(s.name);
            if (cur_certain)
                scan.certain_enums.insert(s.name);
        }
    }
    void visit(const ClassDeclStmt& s) override {
        out.insert(s.name); // a class is visible to its own methods
    }
    void visit(const FuncDeclStmt& s) override {
        if (cur_certain)
            scan.certain_funcs.push_back(&s);
    }
};

static PreScan collect_globals(const std::vector<std::unique_ptr<Stmt>>& stmts, NameSet& out, NameSet& enums,
                               const std::vector<std::string>& files) {
    PreScan scan;
    CollectGlobalsVisitor v(out, enums, files, scan);
    v.walk(stmts);
    return scan;
}

// `Name.MEMBER` where Name is a foldable enum already compiled and MEMBER has a literal value:
// the access becomes a constant load. The name must not be shadowed HERE — a local or an
// upvalue of the same name is a different variable, and reading its field is a real lookup.
bool Compiler::fold_enum_member(const Expr& e, Value& out) {
    if (enum_consts_.empty()) // no foldable enum in this program: nothing to look for
        return false;
    auto* ix = dynamic_cast<const IndexExpr*>(&e);
    if (!ix)
        return false;
    auto* obj = dynamic_cast<const VarExpr*>(ix->obj.get());
    auto* key = dynamic_cast<const StringExpr*>(ix->key.get());
    if (!obj || !key)
        return false;
    auto en = enum_consts_.find(obj->name);
    if (en == enum_consts_.end())
        return false;
    if (resolve_name(obj->name).kind != NameRef::Global)
        return false; // shadowed here: a real lookup, not a constant
    auto member = en->second.find(key->value);
    if (member == en->second.end())
        return false;
    out = member->second;
    return true;
}

// The order of resolve_name, which cannot serve here: it would capture the constant. The value needs no check that the
// declaration has run: it is only known to the code compiled after it, and the name cannot be declared twice in its scope.
const Value* Compiler::known_const(const std::string& name) const {
    for (auto it = fn_stack_.rbegin(); it != fn_stack_.rend(); ++it) {
        if (const int* reg = it->scopes.regs.find(name)) {
            const ConstInfo* known = it->scopes.consts.find(name);
            return known != nullptr && known->reg == *reg ? &known->value : nullptr;
        }
    }
    return nullptr;
}

const Value* Compiler::outer_const(const std::string& name) const {
    return fn_stack_.back().scopes.regs.contains(name) ? nullptr : known_const(name);
}

// A value known at COMPILE TIME: a literal, a member of a frozen enum, or a constant holding a number. The three are always
// asked together — by the switch table, by an operand and by a member read.
bool Compiler::const_value(const Expr& e, Value& out) {
    if (literal_value(e, out) || fold_enum_member(e, out))
        return true;
    auto* var = dynamic_cast<const VarExpr*>(&e);
    const Value* known = var != nullptr ? known_const(var->name) : nullptr;
    if (known == nullptr)
        return false;
    out = *known;
    return true;
}

// The form of `op` that reads its RIGHT operand from the constant pool, or HALT when it has none.
static Op k_form(Op op) {
    switch (op) {
    case Op::ADD:
        return Op::ADDK;
    case Op::SUB:
        return Op::SUBK;
    case Op::MUL:
        return Op::MULK;
    case Op::MOD:
        return Op::MODK;
    case Op::EQ:
        return Op::EQK;
    case Op::NEQ:
        return Op::NEQK;
    case Op::GT:
        return Op::GTK;
    case Op::LT:
        return Op::LTK;
    case Op::GE:
        return Op::GEK;
    case Op::LE:
        return Op::LEK;
    default:
        return Op::HALT;
    }
}

// Switches `op` to its K form when the right operand is known at compile time and its index fits the field:
// the literal then costs no LOAD_K. Only the RIGHT side: `a + b` is not `b + a` for a string or an instance
// with __add.
bool Compiler::const_operand(Op& op, const Expr& right, PoolIdx& index) {
    Op k = k_form(op);
    if (k == Op::HALT || !const_key(right, index))
        return false;
    op = k;
    return true;
}

// A value known at compile time (a literal, a field name, a frozen enum member, a constant) whose pool index fits the field:
// the instruction can then read it from the pool, with no LOAD_K.
bool Compiler::const_key(const Expr& e, PoolIdx& index) {
    Value v;
    if (!const_value(e, v))
        return false;
    PoolIdx idx = chunk.add_constant(v);
    if (idx > k_field_max)
        return false;
    index = idx;
    return true;
}

// R[dest] = R[obj][name], the name being a field written in the source.
void Compiler::emit_get_member(int dest, int obj_r, const std::string& name) {
    PoolIdx idx = chunk.add_constant(Value(name));
    if (idx <= k_field_max) {
        chunk.emit(make_abc(Op::GET_INDEXK, dest, obj_r, idx));
        return;
    }
    int key_r = alloc_reg();
    chunk.emit(make_abx(Op::LOAD_K, key_r, idx));
    chunk.emit(make_abc(Op::GET_INDEX, dest, obj_r, key_r));
}

void Compiler::compile_into(const Expr& e, int dest, bool dest_at_top) {
    // The direct paths below need dest < reg_top_, so that operand temporaries never overlap it.
    if (dest_at_top)
        reserve_regs_to(dest + 1);
    if (auto* n = dynamic_cast<const NumberExpr*>(&e)) {
        chunk.emit(
            make_abx(Op::LOAD_K, dest, chunk.add_constant(n->is_integer ? Value(n->ival) : num_value(n->value))));
    } else if (auto* s = dynamic_cast<const StringExpr*>(&e)) {
        chunk.emit(make_abx(Op::LOAD_K, dest, chunk.add_constant(Value(s->value))));
    } else if (auto* b = dynamic_cast<const BoolExpr*>(&e)) {
        chunk.emit(make_abx(Op::LOAD_K, dest, chunk.add_constant(Value::make_bool(b->value))));
    } else if (dynamic_cast<const NilExpr*>(&e)) {
        chunk.emit(make_abc(Op::LOAD_NIL, dest, 0, 0));
    } else if (auto* var = dynamic_cast<const VarExpr*>(&e);
               const Value* known = var ? outer_const(var->name) : nullptr) {
        chunk.emit(make_abx(Op::LOAD_K, dest, chunk.add_constant(*known)));
    } else if (auto* bin = dynamic_cast<const BinaryExpr*>(&e); bin && bin->op != '&' && bin->op != '|') {
        // The final op lands in dest with no MOVE; every caller has dest < reg_top_, so operand temporaries never
        // overlap it.
        int saved = reg_top_;
        emit_binary(*bin, dest);
        reg_top_ = saved;
    } else if (auto* un = dynamic_cast<const UnaryExpr*>(&e)) {
        int saved = reg_top_;
        emit_unary(*un, dest);
        reg_top_ = saved;
    } else if (auto* ix = dynamic_cast<const IndexExpr*>(&e)) {
        int saved = reg_top_;
        emit_index(*ix, dest);
        reg_top_ = saved;
    } else if (auto* choice = dynamic_cast<const IfExpr*>(&e)) {
        emit_if_value(*choice, dest, dest_at_top);
    } else if (auto* call = dynamic_cast<const CallExpr*>(&e);
               const InlineFn* f = call != nullptr ? inline_target(*call) : nullptr) {
        emit_inline(*call, *f, dest);
    } else {
        int saved = reg_top_;
        if (dest_at_top)
            reg_top_ = dest; // a call, a map, an array MAY land on dest, and then needs no MOVE
        e.accept(*this);
        if (last_reg_ != dest)
            chunk.emit(make_abc(Op::MOVE, dest, last_reg_, 0));
        reg_top_ = saved;
    }
}

#ifdef OLLIN_DEBUGGER
static std::shared_ptr<const DebugInfo::Names> visible_names(const ScopeTables& scopes) {
    std::map<std::string, int> names;
    scopes.regs.collect(names);
    return std::make_shared<DebugInfo::Names>(names.begin(), names.end());
}

// `obj.field` or `list[2]`, as the debugger names them. A key computed as the program runs has no name here.
static void element_written(const std::string* container, const Expr& key, std::vector<std::string>& out) {
    if (!container)
        return;
    Value literal;
    if (literal_value(key, literal))
        out.push_back(*container + element_path(literal));
}

static std::vector<std::string> writes_of(const Stmt& s) {
    std::vector<std::string> out;
    s.written_names(out);
    if (auto* decl = dynamic_cast<const VarDeclStmt*>(&s)) {
        if (!decl->values.empty())
            out = decl->names;
    } else if (auto* one = dynamic_cast<const IndexAssignStmt*>(&s)) {
        element_written(one->obj_expr ? one->obj_expr->variable_name() : &one->obj, *one->key, out);
    } else if (auto* several = dynamic_cast<const MultiAssignStmt*>(&s)) {
        for (const auto& target : several->targets)
            if (auto* element = dynamic_cast<const IndexExpr*>(target.get()))
                element_written(element->obj->variable_name(), *element->key, out);
    }
    return out;
}

void Compiler::emit_marker(const Stmt& s) {
    if (s.line <= 0) // a node the parser made up
        return;
    note_line(s.line, s.file_idx);
    auto& markers = debug_info_.markers;
    auto locals = visible_names(scopes());
    int func = fn().proto_idx;
    if (!markers.empty() && markers.back().func == func && *markers.back().locals == *locals)
        locals = markers.back().locals;
    markers.push_back({s.sloc(), func, (CodeAddr)chunk.current_pos(), std::move(locals), writes_of(s)});
    chunk.emit(make_bx(Op::DEBUG, markers.size() - 1));
}
#else
void Compiler::emit_marker(const Stmt&) {
}
#endif

Chunk Compiler::compile(const Program& prog) {
    chunk.source_files = prog.source_files;
    reg_top_ = 0;
    reg_count_ = 8;
    fn().body = &prog.stmts;
    PreScan scan = collect_globals(prog.stmts, declared_globals_, enum_names_, chunk.source_files);
    for (const FuncDeclStmt* f : scan.certain_funcs)
        global_funcs_.insert(f->name);
#ifndef OLLIN_DEBUGGER // an inlined body has no frame to show, nor to step into
    collect_inlinable(scan.certain_funcs, scan.decls);
#endif
    // An enum whose name is declared once, never reassigned, and declared where the statement is
    // CERTAIN to run has one value per member for the whole program, so `Colour.RED` can become a
    // constant load (see fold_enum_member). A declaration inside a function or under an `if` may
    // never execute, and folding would then hand a value to code that used to fail on a nil enum.
    for (auto& n : scan.certain_enums)
        if (scan.decls[n] == 1 && scan.assigned.count(n) == 0)
            foldable_enums_.insert(n);
    for (auto& n : builtin_module_names())
        declared_globals_.insert(n);
    for (auto& n : builtin_func_names())
        declared_globals_.insert(n);
    declared_globals_.insert("deltaTime");
    declared_globals_.insert("elapsedTime");
    declared_globals_.insert("W");  // the width of the render area, window.width by default
    declared_globals_.insert("H");  // the height of the render area, window.height by default
    declared_globals_.insert("CX");   // the render area's centre X (W / 2)
    declared_globals_.insert("CY");   // the render area's centre Y (H / 2)
    declared_globals_.insert("SIZE"); // min(W, H) — a size that fits either dimension
    // Pre-scan all top-level var/for declarations → registers (like Lua's local in main chunk)
    // collect_funcs=false: top-level functions are in func_table, not in local registers
    std::vector<std::string> top_locals;
    collect_locals(prog.stmts, top_locals, chunk.source_files, false);
    bind_scan_locals(top_locals, {}); // collect_funcs=false: no function here, everything is deferred
    locals_top_ = reg_top_;
    bump_reg_count();

    compile_stmt_seq(prog.stmts);
#ifdef OLLIN_DEBUGGER
    debug_info_.program = visible_names(scopes());
#endif
    // Same guard as for functions: a register is named in one instruction field, and without it a
    // top-level script needing more than k_max_reg of them was silently truncated.
    check_reg_count("top-level code");
    chunk.top_reg_count = (Field)reg_count_; // reg_count_ starts at 8 and only ever grows
    chunk.emit(make_bx(Op::HALT, 0));
    return std::move(chunk);
}

// True when the expression is a call, in any form. Used by multi-return destructuring, which
// must read several values from the call base.
static bool is_call_node(const Expr* e) {
    return dynamic_cast<const CallExpr*>(e) || dynamic_cast<const ExprCallExpr*>(e) ||
           dynamic_cast<const MethodCallExpr*>(e);
}

// Expression that may produce SEVERAL values when it sits last in a list (call arguments,
// array elements, return, destructuring): `...` or a call. Anywhere else it is adjusted to a
// single value. An inlined call is ONE value and sets no result count, so a path that reads one
// (SPREAD_RESULTS, MOVE_RESULTS, CALL_VA…) must never see it.
bool Compiler::is_multi_value_call(const Expr* e) const {
    if (!is_call_node(e))
        return false;
    auto* call = dynamic_cast<const CallExpr*>(e);
    return call == nullptr || inline_target(*call) == nullptr;
}

bool Compiler::is_multi_value_expr(const Expr* e) const {
    return dynamic_cast<const VarArgExpr*>(e) || is_multi_value_call(e);
}

void Compiler::visit(const VarDeclStmt& s) {
    note_line(s.line, s.file_idx);

    // Activates a deferred local by moving it from scopes().pending to scopes().regs, which is
    // where lexical scope begins for it, and returns its register. Call it only AFTER compiling
    // the initializers, so that `var a = a` reads the outer `a` and not the local being
    // declared.
    ScopeTables& sc = scopes(); // a deque frame: the reference survives compiling a nested body
    auto activate_local = [&](const std::string& name) -> int {
        int reg = 0;
        if (!sc.pending.pop(name, reg))
            throw std::runtime_error("internal: local '" + name + "' was not reserved by collect_locals");
        sc.regs.set(name, reg);
        return reg;
    };
    // A second alias of the SAME module in this scope emits nothing: the map is already there,
    // filled, and re-running `var name = {}` would empty it.
    if (!s.import_alias_of.empty()) {
        const std::string* prev = sc.aliases.find(s.names[0]);
        if (prev != nullptr && *prev == s.import_alias_of)
            return;
        sc.aliases.set(s.names[0], s.import_alias_of);
    }
    // A const is registered HERE and not at the end of the function: the multi-return path
    // returns early, and `const a, b = f()` silently lost its constness.
    if (s.is_constant)
        for (auto& n : s.names)
            sc.consts.set(n, {});

    // Multi-return: several targets and a single value that is a CALL, in any form — named
    // function, closure, dynamic call, method. The call is compiled at a known base where the VM
    // leaves all its return values (RETURN copies R[A..A+k-1] to base..base+k-1), and we then
    // read base+i.
    // This generalizes the earlier path, which only handled a named CALL_FUNC — hence a crash
    // on closures and lost values for methods and dynamic calls.
    if (s.names.size() > 1 && s.values.size() == 1 && is_multi_value_expr(s.values[0].get())) {
        int base = reg_top_;
        int n = (int)s.names.size();
        int vals = base; // where the values are, read without recomposing them
        if (dynamic_cast<const VarArgExpr*>(s.values[0].get())) {
            // var a, b = ... gives n varargs at base, nil-padded, with last_results_ = n
            chunk.emit(make_abc(Op::LOAD_VARARGS, base, n, 0));
        } else {
            s.values[0]->accept(*this); // a call: k return values, last_results_ = k
            vals = last_reg_;
        }
        keep_regs_counted(vals + n); // these registers are live, read just below
        // Nil out the targets beyond what the call returned (k < n): otherwise they would read
        // stale registers, and `var a, b = len(x)` must leave b nil.
        chunk.emit(make_abc(Op::SPREAD_RESULTS, vals, n, 0));
        for (int i = 0; i < n; ++i) {
            if (s.is_global) {
                chunk.emit(make_abx(Op::STORE_GLOBAL, (vals + i), chunk.add_identifier(s.names[i])));
            } else {
                int dest = activate_local(s.names[i]); // the call is compiled, so this is safe
                if (vals + i != dest)
                    chunk.emit(make_abc(Op::MOVE, dest, (vals + i), 0));
            }
        }
        reg_top_ = base;
        return;
    }

    // 'global' declaration → store into the VM-wide globals table
    if (s.is_global) {
        // Normal: parallel assignment (or nil when no value)
        for (int i = 0; i < (int)s.names.size(); ++i) {
            int saved = reg_top_;
            int src = alloc_reg();
            if (i < (int)s.values.size()) {
                compile_into(*s.values[i], src);
            } else {
                chunk.emit(make_abc(Op::LOAD_NIL, src, 0, 0));
            }
            chunk.emit(make_abx(Op::STORE_GLOBAL, src, chunk.add_identifier(s.names[i])));
            reg_top_ = saved;
        }
        return;
    }

    // Compile every initializer into its reserved register while the local is NOT yet active,
    // so that `var a = a` reads the outer `a`. Every target's initializer therefore sees the
    // scope as it was before the declaration.
    for (int i = 0; i < (int)s.names.size(); ++i) {
        // The register reserved for a still-deferred local, which is not activated yet.
        const int* reserved = sc.pending.find(s.names[i]);
        if (reserved == nullptr)
            throw std::runtime_error("internal: local '" + s.names[i] + "' was not reserved by collect_locals");
        int dest = *reserved;
        if (i < (int)s.values.size()) {
            compile_into(*s.values[i], dest);
            Value known;
            if (s.is_constant && const_value(*s.values[i], known) && known.is_number())
                sc.consts.set(s.names[i], {dest, known});
        } else {
            chunk.emit(make_abc(Op::LOAD_NIL, dest, 0, 0));
        }
    }
    // With the initializers compiled, the locals become visible from here on.
    for (auto& n : s.names)
        activate_local(n);
}

void Compiler::compile_stmt(const Stmt& s) {
    if (s.is_step())
        emit_marker(s);
    s.accept(*this);
}

static bool body_has_func(const std::vector<std::unique_ptr<Stmt>>& body); // defined below

static bool body_has_loop(const std::vector<std::unique_ptr<Stmt>>& body); // defined below
static bool stmt_own_func(const Stmt& s);                                   // defined below

// The temporaries of a statement are freed once it is compiled, so the next one reuses them.
// They are also EMPTIED when the frame can outlive the statement for long. A register is not
// cleared by the statement that used it, so a value stored somewhere else — `global keep = []`
// builds the array in a temporary, then copies it — stays held by that temporary until another
// statement happens to write it. In a frame that lives as long as the program (the top level, under
// a graphics loop) that never comes, and the value outlives every way the script has to drop it.
// A statement that runs ONCE per call pays one instruction to empty them; one inside a loop does
// not, since the next turn rewrites its temporaries.
void Compiler::compile_stmt_seq(const std::vector<std::unique_ptr<Stmt>>& body) {
    for (auto& stmt : body) {
        int saved = reg_top_;
        // reg_count_ is lowered for the statement, so that it says how high THIS one went.
        int outer_count = reg_count_;
        reg_count_ = saved;
        compile_stmt(*stmt);
        int hi = reg_count_;
        reg_count_ = std::max(outer_count, hi);
        reg_top_ = saved;
        bool runs_once = fn().continue_patches.empty(); // the loops open in this function
        // Nothing runs after a return, and a statement carrying a function leaves its captured
        // registers to the closing of their upvalues.
        if (hi > saved && fn().clear_temps && runs_once && !dynamic_cast<const ReturnStmt*>(stmt.get()) &&
            !stmt_carries_func(*stmt))
            chunk.emit(make_abc(Op::CLEAR_REGS, saved, hi - saved, 0));
    }
}

void Compiler::bind_scan_locals(const std::vector<std::string>& names, const NameSet& funcs, const NameSet& skip) {
    ScopeTables& sc = scopes();
    for (auto& name : names) {
        if (skip.count(name))
            continue; // the current scope's prologue (a parameter, self, a catch variable): already bound
        if (funcs.count(name))
            // a local function is visible straight away, for recursion and forward references
            sc.regs.set(name, reg_top_++);
        else
            sc.pending.set(name, reg_top_++); // var and const are deferred until their declaration
    }
}

// Registers to keep reserved after a loop. A closure in the body may capture the loop variable
// AND the body's locals: their upvalues stay OPEN — they point into the registers — until the
// frame returns, so handing those registers back to temporaries would overwrite the captured
// values. compile_block has already reserved the body's locals (the current reg_top_), and we
// keep the higher of the two.
// Closes every upvalue opened at or above `base`. Emitted at the end of a scope AND at every
// path that leaves one early — a throw, a continue, a break, the end of a loop iteration — which
// is why the same two lines appeared eight times.
void Compiler::close_upvals_from(int base) {
    chunk.emit(make_abc(Op::CLOSE_UPVALS, base, 0, 0));
}

bool Compiler::body_carries_func(const std::vector<std::unique_ptr<Stmt>>& body) {
    auto it = has_func_cache_.find(&body);
    if (it != has_func_cache_.end())
        return it->second;
    bool r = body_has_func(body);
    has_func_cache_.emplace(&body, r);
    return r;
}

bool Compiler::stmt_carries_func(const Stmt& s) {
    if (stmt_own_func(s))
        return true;
    bool found = false;
    s.for_each_body([&](const std::vector<std::unique_ptr<Stmt>>& sub) {
        if (!found)
            found = body_carries_func(sub);
    });
    return found;
}

int Compiler::keep_captured_regs(const std::vector<std::unique_ptr<Stmt>>& body, int loop_vars_top, int recycled_top,
                                 int reg_top_after_body) {
    if (!body_carries_func(body))
        return recycled_top;
    return loop_vars_top > reg_top_after_body ? loop_vars_top : reg_top_after_body;
}

void Compiler::compile_block(const std::vector<std::unique_ptr<Stmt>>& body, const std::string& pre_bound,
                             int pre_bound_reg) {
    // The constants belong to the scope too: without this, `do const x = 1 end` then `var x = 2`
    // refused to assign x, a name with nothing to do with the block's.
    ScopeGuard scope(scopes());
    int saved_top = reg_top_;
    int saved_locals = locals_top_;

    NameSet skip;
    if (!pre_bound.empty()) {
        scopes().regs.set(pre_bound, pre_bound_reg);
        skip.insert(pre_bound);
    }
    std::vector<std::string> block_locals;
    NameSet block_funcs;
    collect_locals(body, block_locals, chunk.source_files, true, &block_funcs);
    bind_scan_locals(block_locals, block_funcs, skip);
    int block_locals_top = reg_top_;
    locals_top_ = block_locals_top;
    bump_reg_count();

    compile_stmt_seq(body);

    bool has_func = body_carries_func(body);
    // A block's locals DIE at its end, so the upvalues opened on them are closed there — the
    // value is copied into the Upvalue and the register stops being watched. Without this, a
    // closure declared in a nested block kept an open upvalue on a register that went back to
    // the temporaries, and the next statement overwrote the captured value (a `do` block
    // returning nil instead of 42, measured). The two loop forms already close per iteration,
    // for the same reason; reserving the registers instead would grow without bound over a file.
    // The variable bound beforehand (the catch variable) is one of them, and its register is BELOW saved_top.
    if (has_func && (reg_top_ > saved_top || !pre_bound.empty()))
        close_upvals_from(pre_bound.empty() ? saved_top : pre_bound_reg);
    reg_top_ = has_func ? block_locals_top : saved_top;
    locals_top_ = saved_locals;
}

static bool is_comparison(Op op) {
    switch (op) {
    case Op::EQ:
    case Op::NEQ:
    case Op::GT:
    case Op::LT:
    case Op::GE:
    case Op::LE:
    case Op::EQK:
    case Op::NEQK:
    case Op::GTK:
    case Op::LTK:
    case Op::GEK:
    case Op::LEK:
        return true;
    default:
        return false;
    }
}

// Compiles the condition of an `if`, `elseif` or `while` as a TEST: every way it can be false is a jump left in
// `false_jumps` for the caller to patch, and truth falls through. An `and` is two tests in a row, so each operand
// gets its own jump instead of going through the value of the `and`.
// The jump that follows a comparison just emitted into a temporary is a COND_JUMP: the comparison takes it itself
// and does not write its boolean, which nothing reads. A condition that merely NAMES a variable keeps `test`
// even when the instruction before it is a comparison into that variable (`x = a < b` then `if x`): x is read later.
// The left side of an `and` is not the value of the condition, only what `and` looks at: a number passes there,
// unless it comes from the __lt or the __eq of a comparison, whose COND_JUMP is a condition everywhere.
void Compiler::compile_condition(const Expr& cond, std::vector<size_t>& false_jumps, Op test) {
    auto* bin = dynamic_cast<const BinaryExpr*>(&cond);
    if (bin && bin->op == '&') {
        compile_condition(*bin->left, false_jumps, Op::JUMP_IF_FALSE);
        compile_condition(*bin->right, false_jumps, test);
        return;
    }
    int saved = reg_top_;
    cond.accept(*this);
    int cond_r = last_reg_;
    reg_top_ = saved;
    bool fused = bin && !chunk.code.empty() && is_comparison(static_cast<Op>(i_op(chunk.code.back()))) &&
                 i_a(chunk.code.back()) == (Field)cond_r;
    false_jumps.push_back(chunk.emit_jump(fused ? Op::COND_JUMP : test, cond_r));
}

void Compiler::visit(const WhileStmt& s) {
    note_line(s.line, s.file_idx);
    CodeAddr loop_start = chunk.current_pos();
    emit_marker(s);
    std::vector<size_t> exit_patches;
    compile_condition(*s.cond, exit_patches);

    fn().break_patches.push_back({{}, try_depth_});
    fn().continue_patches.push_back({{}, try_depth_});
    int body_base = reg_top_;
    compile_block(s.body);
    // A continue LEAVES the body without running its end, so the CLOSE_UPVALS that compile_block
    // put there is skipped: the closures of that turn would go on sharing their register with the
    // next turn's. The continue path therefore closes them itself, on its own way back — placed
    // AFTER the normal jump, so the ordinary path pays nothing.
    CodeAddr cont_target = loop_start;
    if (!fn().continue_patches.back().patches.empty() && body_carries_func(s.body)) {
        chunk.emit(make_bx(Op::JUMP, loop_start));
        cont_target = chunk.current_pos();
        close_upvals_from(body_base);
    }
    chunk.patch_jumps(fn().continue_patches.back().patches, cont_target);
    fn().continue_patches.pop_back();
    chunk.emit(make_bx(Op::JUMP, loop_start));

    CodeAddr exit_addr = chunk.current_pos();
    // A break leaves the body the same way, so the exit closes too — once, on the way out. The
    // two `for` forms have always done this; the while had neither of the two points.
    if (body_carries_func(s.body))
        close_upvals_from(body_base);
    chunk.patch_jumps(exit_patches, exit_addr);
    chunk.patch_jumps(fn().break_patches.back().patches, exit_addr);
    fn().break_patches.pop_back();
}

void Compiler::visit(const IfStmt& s) {
    note_line(s.line, s.file_idx);
    std::vector<size_t> end_patches;

    std::vector<size_t> next_patches;
    compile_condition(*s.cond, next_patches);

    // The jump to the end is only needed when a branch FOLLOWS: without one it lands on the
    // next instruction, and that dead jump was executed every time the branch was taken.
    bool has_more = !s.else_ifs.empty() || !s.else_body.empty();
    compile_block(s.then_body);
    if (has_more)
        end_patches.push_back(chunk.emit_jump(Op::JUMP));

    for (size_t k = 0; k < s.else_ifs.size(); ++k) {
        auto& ei = s.else_ifs[k];
        chunk.patch_jumps(next_patches, chunk.current_pos());
        next_patches.clear();
        note_line(ei.line, s.file_idx);
        compile_condition(*ei.cond, next_patches);
        compile_block(ei.body);
        if (k + 1 < s.else_ifs.size() || !s.else_body.empty())
            end_patches.push_back(chunk.emit_jump(Op::JUMP));
    }

    chunk.patch_jumps(next_patches, chunk.current_pos());
    compile_block(s.else_body);

    CodeAddr end_addr = chunk.current_pos();
    chunk.patch_jumps(end_patches, end_addr);
}

// The integer values of every case, when they are ALL known at compile time and their span is
// small enough for a table. A constant counts, and so does an enum member (see known_const and
// fold_enum_member) — which is what makes the table reach the switch one actually writes, on a
// state or a tile kind rather than on bare numbers. An empty answer means "use the comparison
// chain": a string, a computed value, a mixture of types, or `case 1` next to `case 1000000`,
// whose table would hold a million entries for two arms.
bool Compiler::switch_table_values(const SwitchStmt& s, std::vector<std::vector<int64_t>>& out, int64_t& lo,
                                   int64_t& hi) {
    static const uint64_t MAX_SPAN = 1024;
    lo = INT64_MAX;
    hi = INT64_MIN;
    size_t count = 0;
    out.clear();
    out.resize(s.cases.size());
    for (size_t ai = 0; ai < s.cases.size(); ++ai) {
        for (auto& ve : s.cases[ai].values) {
            Value v;
            if (!const_value(*ve, v))
                return false;
            if (!v.is_integer())
                return false;
            out[ai].push_back(v.ival);
            lo = v.ival < lo ? v.ival : lo;
            hi = v.ival > hi ? v.ival : hi;
            ++count;
        }
    }
    if (count == 0)
        return false;
    // The span is measured UNSIGNED: `case` values reach the bounds of the 64-bit integer, and
    // `hi - lo` then overflows — the wrapped value passed this test, and the table below tried to
    // allocate a vector of that size (checked: "cannot create std::vector larger than max_size()").
    // hi >= lo holds, so the unsigned difference is the exact span.
    return (uint64_t)hi - (uint64_t)lo < MAX_SPAN;
}

// ONE layout for both paths, so nothing has to be kept in agreement: the comparison chain, then
// the arms in order, then the else body. What the table adds is a PREFIX — a single SWITCH that
// indexes the arms — and without it execution simply falls into the chain, which is what the
// switch has always done.
//
// The chain is therefore ALWAYS emitted, and it is not a leftover: a subject can be an instance
// whose `__eq` decides the match, and only the chain can call that method (verified against the
// previous binary in both directions). A number never reaches it, so the indexed path pays
// nothing. It compares against the case EXPRESSIONS, as it always has.
void Compiler::visit(const SwitchStmt& s) {
    note_line(s.line, s.file_idx);

    int saved = reg_top_;
    s.subject->accept(*this);
    int subj_r = last_reg_;
    // Reserve the subject's register: a 0-argument call as subject leaves reg_top_ == subj_r,
    // so without this guard evaluating the 'case' values would reallocate over the subject and
    // the wrong branch would be taken. `switch f()` is the case in point.
    if (reg_top_ <= subj_r)
        reserve_regs_to(subj_r + 1);
    int above_subj = reg_top_; // subj_r stays live through every arm

    std::vector<std::vector<int64_t>> table_values;
    int64_t lo = 0;
    int64_t hi = 0;
    bool use_table = switch_table_values(s, table_values, lo, hi);
    PoolIdx table_idx = 0;
    if (use_table) {
        if (chunk.switch_tables.size() >= k_max_pool)
            throw std::runtime_error("compile: too many switch tables (max " + std::to_string(k_max_pool) + ")");
        table_idx = chunk.switch_tables.size();
        chunk.switch_tables.push_back({lo, std::vector<CodeAddr>((size_t)(hi - lo) + 1, 0), 0, 0});
        chunk.emit(make_abx(Op::SWITCH, subj_r, table_idx));
    }

    // The chain, whose jumps to the arms are patched once their addresses are known.
    CodeAddr chain_addr = chunk.current_pos();
    std::vector<std::vector<size_t>> arm_patches(s.cases.size());
    for (size_t ai = 0; ai < s.cases.size(); ++ai)
        for (auto& ve : s.cases[ai].values) {
            reg_top_ = above_subj;
            Op op = Op::EQ;
            PoolIdx val;
            if (!const_operand(op, *ve, val)) {
                ve->accept(*this);
                val = last_reg_;
            }
            int cond_r = alloc_reg();
            reg_top_ = above_subj; // frees the temporary after EQ
            chunk.emit(make_abc(op, cond_r, subj_r, val));
            size_t skip = chunk.emit_jump(Op::COND_JUMP, cond_r);
            arm_patches[ai].push_back(chunk.emit_jump(Op::JUMP));
            chunk.patch_jump(skip, chunk.current_pos());
        }
    size_t no_match_patch = chunk.emit_jump(Op::JUMP); // nothing matched: the else body

    std::vector<size_t> end_patches;
    std::vector<CodeAddr> arm_addr(s.cases.size());
    for (size_t ai = 0; ai < s.cases.size(); ++ai) {
        arm_addr[ai] = chunk.current_pos();
        chunk.patch_jumps(arm_patches[ai], arm_addr[ai]);
        reg_top_ = above_subj;
        compile_block(s.cases[ai].body);
        end_patches.push_back(chunk.emit_jump(Op::JUMP));
    }

    CodeAddr else_addr = chunk.current_pos();
    chunk.patch_jump(no_match_patch, else_addr);
    reg_top_ = above_subj;
    compile_block(s.else_body);

    CodeAddr end_addr = chunk.current_pos();
    chunk.patch_jumps(end_patches, end_addr);
    reg_top_ = saved;

    if (!use_table)
        return;
    SwitchTable& t = chunk.switch_tables[table_idx];
    t.else_addr = else_addr;
    t.other_addr = chain_addr;
    for (auto& e : t.targets)
        e = else_addr; // a hole in the span is a number matching no case, so the else body
    for (size_t ai = 0; ai < table_values.size(); ++ai)
        for (int64_t v : table_values[ai]) {
            CodeAddr& slot = t.targets[(size_t)(v - lo)];
            if (slot == else_addr)
                slot = arm_addr[ai]; // a value repeated across arms belongs to the FIRST, as the chain gives it
        }
}

// A break and a continue jump to an address of the CURRENT function, and the loop frames are the
// current function's, so a lambda declared in a loop simply has none: nothing but emptiness needs
// testing. Such a break used to compile and jump into the enclosing function's code — the loop's
// body was skipped outright, silently.
void Compiler::check_jump_scope(const Stmt& s, const std::vector<JumpTargets>& frames, const char* what) {
    if (frames.empty())
        throw std::runtime_error(s.sloc().str(chunk.source_files) + ": " + what + " outside loop");
}

// A jump that leaves try blocks behind must POP their handlers: jumping over the POP_TRY left them
// on the VM's stack, and an error raised long after the loop was caught by them — the catch block
// ran once per iteration the loop had made, then the error reached the engine anyway.
void Compiler::pop_crossed_tries(const JumpTargets& frame) {
    for (int i = frame.try_depth; i < try_depth_; ++i)
        chunk.emit(make_bx(Op::POP_TRY, 0));
}

void Compiler::visit(const BreakStmt& s) {
    // A switch is neither a break's target nor a continue's: a case does not fall through, so the
    // statement can only mean the enclosing loop, which it reaches through the switch.
    check_jump_scope(s, fn().break_patches, "break");
    pop_crossed_tries(fn().break_patches.back());
    fn().break_patches.back().patches.push_back(chunk.emit_jump(Op::JUMP));
}

void Compiler::visit(const ContinueStmt& s) {
    check_jump_scope(s, fn().continue_patches, "continue");
    pop_crossed_tries(fn().continue_patches.back());
    fn().continue_patches.back().patches.push_back(chunk.emit_jump(Op::JUMP));
}

void Compiler::visit(const AssignStmt& s) {
    note_line(s.line, s.file_idx);
    // Every function frame, the one being compiled included: a constant captured from an
    // enclosing function is no more assignable than one declared here.
    for (auto it = fn_stack_.rbegin(); it != fn_stack_.rend(); ++it)
        if (it->scopes.consts.contains(s.name))
            throw std::runtime_error(where(s) + ": cannot assign to const '" + s.name + "'");
    NameRef target = resolve_target(s.name, s);
    bool local = target.kind == NameRef::Local;
    if (s.op == '\0' && local) {
        compile_into(*s.value, target.index);
        return;
    }
    int saved = reg_top_;
    if (s.op == '\0') {
        s.value->accept(*this);
        store_name(target, s.name, last_reg_);
    } else {
        // A local is read and written where it is: the right side is evaluated before the operation writes it.
        int cur = local ? target.index : alloc_reg();
        load_name(target, s.name, cur);
        Op op = binary_arith_opcode(s.op);
        PoolIdx rhs;
        if (!const_operand(op, *s.value, rhs)) {
            s.value->accept(*this);
            rhs = last_reg_;
        }
        int res = cur;
        if (!local) {
            res = alloc_reg();
            bump_reg_count();
        }
        chunk.emit(make_abc(op, res, cur, rhs));
        store_name(target, s.name, res);
    }
    reg_top_ = saved;
}

void Compiler::visit(const ExprStmt& s) {
    note_line(s.line, s.file_idx);
    int saved = reg_top_;
    s.expr->accept(*this);
    reg_top_ = saved;
}

void Compiler::visit(const ThrowStmt& s) {
    note_line(s.line, s.file_idx);
    int saved = reg_top_;
    s.value->accept(*this);
    int r = last_reg_;
    chunk.emit(make_abc(Op::THROW, r, 0, 0));
    reg_top_ = saved;
}

void Compiler::visit(const TryCatchStmt& s) {
    note_line(s.line, s.file_idx);
    int saved_top = reg_top_;

    // catch_r must be known before TRY is emitted, so it is pre-allocated as a temporary.
    int catch_r = 0;
    if (!s.catch_var.empty()) {
        catch_r = reg_top_++;
        bump_reg_count();
    }

    size_t try_patch = chunk.emit_jump(Op::TRY, catch_r);
    // The handler is live for the BODY only: unwind_to_handler pops it before the catch runs, and
    // the else body comes after POP_TRY. So only the body raises the depth a jump has to undo.
    int try_base = reg_top_;
    ++try_depth_;
    compile_block(s.try_body);
    --try_depth_;
    chunk.emit(make_bx(Op::POP_TRY, 0));
    size_t else_patch = chunk.emit_jump(Op::JUMP);

    chunk.patch_jump(try_patch, chunk.current_pos());
    // A throw LEAVES the body without running its end, so the block's own CLOSE_UPVALS never
    // executes: it is emitted again here, where control lands. The body's locals are dead at
    // this point, and one declared BEFORE the try keeps its open upvalue (its register is below
    // try_base).
    if (body_carries_func(s.try_body))
        close_upvals_from(try_base);

    // Catch block: catch_var keeps catch_r, other locals are scoped as usual.
    compile_block(s.catch_body, s.catch_var, catch_r);

    size_t end_patch = chunk.emit_jump(Op::JUMP);
    chunk.patch_jump(else_patch, chunk.current_pos());
    compile_block(s.else_body);
    chunk.patch_jump(end_patch, chunk.current_pos());

    if (!body_carries_func(s.try_body) && !body_carries_func(s.catch_body) && !body_carries_func(s.else_body))
        reg_top_ = saved_top;
}

Compiler::FuncScope::FuncScope(Compiler& comp)
    : c(comp), top(comp.reg_top_), count(comp.reg_count_), locals(comp.locals_top_) {
    // The new function gets a frame of its own — its name tables, its upvalue indexes, the loops
    // open in it, and from compile_func_body its proto. The enclosing function's frame stays
    // exactly where it is, still reachable for resolving an upvalue.
    c.fn_stack_.emplace_back();
    c.fn().try_floor = c.try_depth_; // this body's returns are relative to HERE
    c.reg_top_ = 0;
    c.reg_count_ = 0;
    c.locals_top_ = 0;
}

Compiler::FuncScope::~FuncScope() {
    c.fn_stack_.pop_back();
    c.reg_top_ = top;
    c.reg_count_ = count;
    c.locals_top_ = locals;
}

FuncIdx Compiler::compile_func_body(const std::string& name, const std::vector<std::string>& params,
                                    const std::vector<std::unique_ptr<Expr>>& defaults,
                                    const std::vector<std::unique_ptr<Stmt>>& body, bool variadic, bool is_static,
                                    bool with_self, SourceLoc defaults_loc,
                                    const std::function<void(FuncIdx)>& on_registered) {
    FuncScope scope(*this);
    // Derived, not passed: an instance method named `init` IS the constructor, and both facts are
    // already arguments here. A caller with with_self = false — a plain function, a lambda —
    // cannot be one.
    fn().in_ctor = with_self && is_ctor_name(name);
    fn().clear_temps = body_has_loop(body);
    fn().body = &body;

    // Instance method: self in R[0], parameters from R[1]. Otherwise parameters from R[0].
    int n_params = (int)params.size();
    int first = with_self ? 1 : 0;
    int n_fixed = n_params + first;
    ScopeTables& sc = scopes();
    if (with_self)
        sc.regs.set("self", 0);
    for (int i = 0; i < n_params; ++i)
        sc.regs.set(params[i], i + first);
    reg_top_ = n_fixed;

    // The prologue names seed the pre-scan, so redeclaring a parameter with 'var' is caught, and
    // they go in `skip` because they already have their register.
    std::vector<std::string> body_locals;
    NameSet skip(params.begin(), params.end());
    if (with_self) {
        body_locals.push_back("self");
        skip.insert("self");
    }
    body_locals.insert(body_locals.end(), params.begin(), params.end());
    NameSet body_funcs;
    collect_locals(body, body_locals, chunk.source_files, true, &body_funcs);
    bind_scan_locals(body_locals, body_funcs, skip);
    locals_top_ = reg_top_;
    reg_count_ = reg_top_;

    size_t jump_patch = chunk.emit_jump(Op::JUMP); // over the body, which is inlined here
    CodeAddr func_addr = chunk.current_pos();

    // Defaults: for an instance method index 0 is self, which has none.
    std::vector<Value> defs(n_fixed);
    for (int i = 0; i < n_params; ++i)
        defs[i + first] = (i < (int)defaults.size() && defaults[i])
                              ? eval_constant(*defaults[i], chunk.source_files, defaults_loc)
                              : Value{};
    PoolIdx defaults_idx = chunk.add_func_defaults(std::move(defs));

    FuncProto fp{func_addr, (Field)n_fixed, variadic, is_static, defaults_idx, 0, {}};
    FuncIdx func_idx = chunk.add_func(fp);
    chunk.func_debug.push_back({name, func_addr, 0}); // add_func appends, so this entry has the same index

    fn_stack_.back().proto_idx = func_idx;
    if (on_registered)
        on_registered(func_idx);

    compile_stmt_seq(body);
    emit_implicit_return(!body.empty() && dynamic_cast<const ReturnStmt*>(body.back().get()));

    check_reg_count("function");
    chunk.funcs[func_idx].reg_count = (Field)reg_count_;
    chunk.patch_jump(jump_patch, chunk.current_pos());
    chunk.func_debug[func_idx].end = chunk.current_pos();
#ifdef OLLIN_DEBUGGER
    debug_info_.captured.resize(chunk.func_debug.size());
    for (const auto& up : fn().upvals)
        debug_info_.captured[func_idx].push_back({up.first, up.second});
    debug_info_.outer.resize(chunk.func_debug.size());
    for (size_t i = fn_stack_.size() - 1; i-- > 0;) {
        const auto around = visible_names(fn_stack_[i].scopes);
        for (const auto& [local, reg] : *around)
            debug_info_.outer[func_idx].push_back({local, i > 0 ? -1 : reg});
    }
#endif
    return func_idx;
}

void Compiler::visit(const FuncDeclStmt& s) {
    note_line(s.line, s.file_idx);
    // The question is not "am I inside a function" but "does this name have a local register
    // here" — collect_locals reserves one for a func declared in a BLOCK, top level included.
    // Deciding by in_function() compiled a `func` inside a top-level `do` as a global while
    // binding it as a local, so its register stayed empty: `var g = h` gave nil.
    bool is_local = scopes().regs.contains(s.name);
    // A global function is pre-registered in func_table so that its recursive calls, compiled before its upvalues are
    // known, are direct (CALL_FUNC) unless its body MAY capture a variable — then they read the closure from the
    // global (CALL_DYN). Deciding by "the enclosing function has locals" sent every recursive function declared
    // after a top-level `var` through CALL_DYN: +26 % on fib, for a function that captures nothing. One living in a
    // local register gets no entry.
    bool may_close = !is_local && may_capture(s.body);
    FuncIdx func_idx =
        compile_func_body(s.name, s.params, s.defaults, s.body, s.variadic, false, false, s.sloc(), [&](FuncIdx idx) {
            if (!is_local)
                func_table[s.name] = FuncInfo{idx, (int)s.params.size(), s.variadic, may_close};
        });

    bool has_upvals = !chunk.funcs[func_idx].upvals.empty();
    // A CALL_FUNC already emitted for a function that turns out to be a closure would run it without its upvalues.
    if (has_upvals && !is_local && !may_close)
        throw std::logic_error(s.sloc().str(chunk.source_files) + ": internal error: '" + s.name +
                               "' captures a variable that may_capture did not see");

    if (is_local) {
        // Stored in the local register pre-allocated by collect_locals, with no func_table entry
        // and no access to globals.
        int dest = *scopes().regs.find(s.name);
        chunk.emit(make_abx(has_upvals ? Op::MAKE_CLOSURE : Op::LOAD_FUNC, dest, func_idx));
        return;
    }
    // Top level: LOAD_FUNC (or MAKE_CLOSURE) then STORE_GLOBAL. Needed even without outer
    // variables, so that get_global("draw") works (the WASM auto-detection) and so the function
    // is reachable as a value.
    func_table[s.name].is_closure = has_upvals;
    int tmp = alloc_reg();
    chunk.emit(make_abx(has_upvals ? Op::MAKE_CLOSURE : Op::LOAD_FUNC, tmp, func_idx));
    chunk.emit(make_abx(Op::STORE_GLOBAL, tmp, chunk.add_identifier(s.name)));
    reg_top_--;
}

void Compiler::visit(const FuncExpr& s) {
    const std::string& name = s.name.empty() ? std::string("<lambda>") : s.name;
    FuncIdx func_idx = compile_func_body(name, s.params, s.defaults, s.body, s.variadic, false, false, s.sloc());
    bool has_upvals = !chunk.funcs[func_idx].upvals.empty();
    int dest = alloc_reg();
    chunk.emit(make_abx(has_upvals ? Op::MAKE_CLOSURE : Op::LOAD_FUNC, dest, func_idx));
    last_reg_ = dest;
}

// Compiles each expression into base+i. These are the argument slots of a call and the values
// of a return: the TOP of the scratch area, so compile_into can write the final operation
// straight into the slot — `f(n - 1)` costs SUB alone instead of SUB into a temporary plus a
// MOVE, and a call still lands on its slot without one.
void Compiler::compile_consecutive(int base, const std::vector<std::unique_ptr<Expr>>& exprs, int count) {
    int n = count < 0 ? (int)exprs.size() : count;
    for (int i = 0; i < n; ++i)
        compile_into(*exprs[i], base + i, true);
}

void Compiler::visit(const ReturnStmt& s) {
    note_line(s.line, s.file_idx);
    if (!in_function())
        throw std::runtime_error(s.sloc().str(chunk.source_files) + ": return outside function");
    // Leaving the try blocks of THIS function pops their handlers, as a break does. Doing it here
    // and not in the VM is what keeps it free: popping them on every RETURN cost 1.23 % of the
    // instructions executed by bench_fib, measured, for a check that is useless without a try.
    // ⚠ Popped AFTER the returned values are evaluated, not before: `return x.field` inside a try
    // failed with the handler already gone, so the error escaped its own try — while the same
    // code split over `var v = x.field` then `return v` was caught.
    auto pop_tries = [this]() {
        for (int i = fn().try_floor; i < try_depth_; ++i)
            chunk.emit(make_bx(Op::POP_TRY, 0));
    };
    // A constructor gives the OBJECT whatever it is written to return. The values are still
    // COMPILED — they may have side effects, and they used to run before the VM overwrote the
    // result — but the return hands back self, which an instance method keeps in R[0]. Settling it
    // here removed the frame flag, the saved copy and the rewrite from the VM's three return paths.
    if (fn().in_ctor) {
        int saved_top = reg_top_;
        for (auto& v : s.values) {
            // A value known at compile time has no effect to preserve, and compiling it would
            // emit a LOAD_K nobody reads AND raise reg_count, which every instantiation then
            // reserves. Anything else is compiled: `return f()` must still call f, and a bare
            // name must still be diagnosed when it is undeclared.
            Value ignored;
            if (const_value(*v, ignored))
                continue;
            v->accept(*this);
        }
        reg_top_ = saved_top;
        pop_tries();
        emit_return(0, 1);
        return;
    }
    // return <explicit values>, <call>: when the last returned expression is a call it expands
    // to ALL its values, as in Lua. `return ...` is still handled by spread_varargs.
    if (!s.spread_varargs && !s.values.empty() && is_multi_value_call(s.values.back().get())) {
        int base = reg_top_;
        int n_expl = (int)s.values.size() - 1;
        compile_consecutive(base, s.values, n_expl);
        int want = base + n_expl;
        reg_top_ = want;
        s.values.back()->accept(*this); // a terminal call: k return values, hence last_results_ = k
        if (n_expl == 0)
            base = last_reg_; // nothing to keep contiguous with: return the values where they landed
        else if (last_reg_ != want)
            chunk.emit(make_abc(Op::MOVE_RESULTS, want, last_reg_, 0));
        pop_tries();
        chunk.emit(make_abc(Op::RETURN_SPREAD, base, n_expl, 0));
        return;
    }
    if (s.spread_varargs) {
        int base = reg_top_;
        compile_consecutive(base, s.values);
        pop_tries();
        chunk.emit(make_abc(Op::RETURN_V, base, s.values.size(), 0));
    } else {
        int n = (int)s.values.size();
        if (n == 0) {
            pop_tries();
            emit_return(0, 0);
        } else if (n == 1) {
            // RETURN A,1 copies R[A] into R[0], so ANY register will do: the value is compiled
            // where it falls, instead of being moved to the top of the scratch area first.
            s.values[0]->accept(*this);
            pop_tries();
            emit_return(last_reg_, 1);
        } else {
            int base = reg_top_;
            compile_consecutive(base, s.values);
            pop_tries();
            emit_return(base, n);
        }
    }
}

void Compiler::visit(const NumberExpr& e) {
    last_reg_ = alloc_reg();
    chunk.emit(make_abx(Op::LOAD_K, last_reg_, chunk.add_constant(e.is_integer ? Value(e.ival) : num_value(e.value))));
}

void Compiler::visit(const StringExpr& e) {
    last_reg_ = alloc_reg();
    chunk.emit(make_abx(Op::LOAD_K, last_reg_, chunk.add_constant(Value(e.value))));
}

void Compiler::visit(const InterpExpr& e) {
    note_line(e.line, e.file_idx);
    // Result is literals[0] + str(exprs[0]) + literals[1] + ... + literals[n], joined by CONCAT.
    std::vector<ConcatPiece> pieces;
    for (size_t i = 0; i < e.exprs.size(); ++i) {
        if (!e.literals[i].empty())
            pieces.push_back({nullptr, &e.literals[i]});
        pieces.push_back({e.exprs[i].get(), nullptr});
    }
    if (!e.literals.back().empty() || pieces.empty())
        pieces.push_back({nullptr, &e.literals.back()});
    last_reg_ = compile_concat(pieces);
}

// The operands of a chain `s + a + b ...` whose LEFTMOST operand is a string literal, in order, or false.
// With a string on the left every step of the chain is a concatenation (ADD tests for a string first), so
// the chain is exactly CONCAT of its operands; any other leftmost operand may be a number, and then
// `1 + 2 + "x"` adds before it concatenates.
bool Compiler::concat_chain(const BinaryExpr& e, std::vector<ConcatPiece>& pieces) {
    size_t n = 0; // the `+` of the chain, walked down its left spine before anything is collected
    const Expr* node = &e;
    for (;;) {
        auto* b = dynamic_cast<const BinaryExpr*>(node);
        if (!b || b->op != '+')
            break;
        ++n;
        node = b->left.get();
    }
    if (n == 0 || !dynamic_cast<const StringExpr*>(node))
        return false;
    pieces.resize(n + 1);
    pieces[0] = {node, nullptr};
    node = &e;
    for (size_t i = n; i > 0; --i) {
        auto* b = static_cast<const BinaryExpr*>(node);
        pieces[i] = {b->right.get(), nullptr};
        node = b->left.get();
    }
    return true;
}

// The pieces joined into a fresh register, which is left allocated.
int Compiler::compile_concat(const std::vector<ConcatPiece>& pieces) {
    int w = reg_top_;
    emit_concat(pieces, w);
    reg_top_ = w + 1;
    return w;
}

// R[dest] = the pieces joined. They are compiled into consecutive registers from reg_top_, and a long
// list goes through the accumulator by windows, so that no more than k_concat_window registers are held at once.
void Compiler::emit_concat(const std::vector<ConcatPiece>& pieces, int dest) {
    constexpr int k_concat_window = 64;
    int w = reg_top_;
    size_t i = 0;
    int filled = 0;
    do {
        while (i < pieces.size() && filled < k_concat_window) {
            int r = alloc_reg();
            if (pieces[i].literal)
                chunk.emit(make_abx(Op::LOAD_K, r, chunk.add_constant(Value(*pieces[i].literal))));
            else
                compile_into(*pieces[i].expr, r);
            ++i;
            ++filled;
        }
        bump_reg_count();
        chunk.emit(make_abc(Op::CONCAT, i == pieces.size() ? dest : w, w, filled));
        filled = 1; // the accumulator opens the next window
        reg_top_ = w + 1;
    } while (i < pieces.size());
    reg_top_ = w;
}

void Compiler::visit(const BoolExpr& e) {
    last_reg_ = alloc_reg();
    chunk.emit(make_abx(Op::LOAD_K, last_reg_, chunk.add_constant(Value::make_bool(e.value))));
}

void Compiler::visit(const NilExpr&) {
    last_reg_ = alloc_reg();
    chunk.emit(make_abc(Op::LOAD_NIL, last_reg_, 0, 0));
}

void Compiler::visit(const VarExpr& e) {
    // A constant of an enclosing function: its value, and nothing to capture.
    if (const Value* known = outer_const(e.name)) {
        last_reg_ = alloc_reg();
        chunk.emit(make_abx(Op::LOAD_K, last_reg_, chunk.add_constant(*known)));
        return;
    }
    NameRef ref = resolve_name(e.name);
    if (ref.kind == NameRef::Local) {
        last_reg_ = ref.index;
        return;
    }
    auto fit = ref.kind == NameRef::Global ? func_table.find(e.name) : func_table.end();
    if (ref.kind == NameRef::Global && fit == func_table.end() && !declared_globals_.count(e.name) &&
        !global_funcs_.count(e.name))
        throw std::runtime_error(sloc().str(chunk.source_files) + ": undeclared variable '" + e.name + "'");
    last_reg_ = alloc_reg();
    if (fit != func_table.end() && !fit->second.is_closure)
        chunk.emit(make_abx(Op::LOAD_FUNC, last_reg_, fit->second.func_idx));
    else
        load_name(ref, e.name, last_reg_);
}

void Compiler::visit(const BinaryExpr& e) {
    // and (&) / or (|) short-circuit: the right side is evaluated only when needed, and the
    // result is a VALUE as in Lua — `a and b` is a when a is nil or false, b otherwise; `a or b` is
    // b then, a otherwise. The AND opcode remains in use for chained comparisons,
    // where both sides are already computed.
    if (e.op == '&' || e.op == '|') {
        // The left operand is compiled INTO dst: the value of the whole expression is the left
        // one whenever the short circuit fires, so copying it there afterwards was a MOVE per
        // evaluation.
        int dst = alloc_reg();
        compile_into(*e.left, dst);
        if (e.op == '&') {
            // a nil or false: keep a, already in dst, and skip evaluating b
            size_t skip = chunk.emit_jump(Op::JUMP_IF_FALSE, dst);
            e.right->accept(*this);
            chunk.emit(make_abc(Op::MOVE, dst, last_reg_, 0));
            chunk.patch_jump(skip, chunk.current_pos());
        } else {
            // a nil or false: evaluate b, otherwise keep a
            size_t eval_right = chunk.emit_jump(Op::JUMP_IF_FALSE, dst);
            size_t done = chunk.emit_jump(Op::JUMP);
            chunk.patch_jump(eval_right, chunk.current_pos());
            e.right->accept(*this);
            chunk.emit(make_abc(Op::MOVE, dst, last_reg_, 0));
            chunk.patch_jump(done, chunk.current_pos());
        }
        reg_top_ = dst + 1;
        last_reg_ = dst;
        return;
    }
    emit_binary(e, -1);
}

void Compiler::visit(const IfExpr& e) {
    int dst = alloc_reg();
    emit_if_value(e, dst, true);
    last_reg_ = dst;
}

// Each branch writes `dest` with its last operation: `dest` may be a variable the condition and the branches read.
void Compiler::emit_if_value(const IfExpr& e, int dest, bool dest_at_top) {
    std::vector<size_t> to_else;
    compile_condition(*e.cond, to_else);
    compile_into(*e.then_value, dest, dest_at_top);
    size_t to_end = chunk.emit_jump(Op::JUMP);
    chunk.patch_jumps(to_else, chunk.current_pos());
    compile_into(*e.else_value, dest, dest_at_top);
    chunk.patch_jump(to_end, chunk.current_pos());
}

void Compiler::emit_binary(const BinaryExpr& e, int dest) {
    if (std::vector<ConcatPiece> pieces; concat_chain(e, pieces)) {
        if (dest < 0)
            dest = compile_concat(pieces);
        else
            emit_concat(pieces, dest);
        last_reg_ = dest;
        return;
    }
    e.left->accept(*this);
    int r_l = last_reg_;
    // Protect the left result's register: a 0-argument call — or any expression leaving
    // reg_top_ <= r_l — would otherwise see the right operand overwrite it.
    if (reg_top_ <= r_l)
        reserve_regs_to(r_l + 1);
    Op op = binary_arith_opcode(e.op);
    PoolIdx rhs;
    if (!const_operand(op, *e.right, rhs)) {
        e.right->accept(*this);
        rhs = last_reg_;
    }
    dest = dest_or_alloc(dest);
    chunk.emit(make_abc(op, dest, r_l, rhs));
    last_reg_ = dest;
}

// a < b < c: each operand in its own register, comparisons taken pairwise, AND at the end.
void Compiler::visit(const ChainedCompareExpr& e) {
    int n = (int)e.operands.size(); // n operands, n-1 operators

    // Evaluate every operand into contiguous temporaries.
    int base_tmp = reg_top_;
    std::vector<int> regs;
    for (int i = 0; i < n; i++) {
        e.operands[i]->accept(*this);
        regs.push_back(last_reg_);
        if (last_reg_ >= reg_top_) {
            reserve_regs_to(last_reg_ + 1);
        }
    }

    // Allocate n-1 registers for the comparison results.
    int cmp_base = reg_top_;
    reserve_regs_to(reg_top_ + n - 1);

    for (int i = 0; i < n - 1; i++)
        chunk.emit(make_abc(binary_arith_opcode(e.ops[i]), (cmp_base + i), regs[i], regs[i + 1]));

    // Fold the partial results together with AND, into cmp_base.
    for (int i = 1; i < n - 1; i++)
        chunk.emit(make_abc(Op::AND, cmp_base, cmp_base, (cmp_base + i)));

    last_reg_ = cmp_base;
    reg_top_ = base_tmp; // frees every temporary after the expression
}

void Compiler::visit(const UnaryExpr& e) {
    emit_unary(e, -1);
}

void Compiler::emit_unary(const UnaryExpr& e, int dest) {
    Value folded;
    if (negated_literal(e, folded)) {
        dest = dest_or_alloc(dest);
        chunk.emit(make_abx(Op::LOAD_K, dest, chunk.add_constant(folded)));
    } else {
        e.operand->accept(*this);
        int r_in = last_reg_;
        dest = dest_or_alloc(dest);
        chunk.emit(make_abc(unary_opcode(e.op), dest, r_in, 0));
    }
    last_reg_ = dest;
}

bool Compiler::emit_multi_tail(const std::vector<std::unique_ptr<Expr>>& args, int dest) {
    if (dynamic_cast<const VarArgExpr*>(args.back().get()) != nullptr)
        return true; // `...`: the VM reads the frame's varargs, nothing to emit here
    // A call: its k values must sit contiguously at `dest`, which is where the VM expects them.
    reg_top_ = dest;
    args.back()->accept(*this);
    if (last_reg_ != dest) // the nested call spread elsewhere, so recompose at `dest`
        chunk.emit(make_abc(Op::MOVE_RESULTS, dest, last_reg_, 0));
    return false;
}

void Compiler::emit_spread_call(const std::vector<std::unique_ptr<Expr>>& args,
                                const std::function<void(int)>& emit_callee) {
    int n_fixed = (int)args.size() - 1;
    int func_slot = reg_top_++; // the callee sits BELOW the argument block, so an expansion never overwrites it
    bump_reg_count();
    int call_base = reg_top_;
    compile_consecutive(call_base, args, n_fixed);
    emit_callee(func_slot);
    // CALL_VARARGS takes the frame's varargs, CALL_VA the values the tail call left at
    // call_base + n_fixed; either way argc is the FIXED count and the VM adds the rest.
    bool is_vararg = emit_multi_tail(args, call_base + n_fixed);
    Op op = is_vararg ? Op::CALL_VARARGS : Op::CALL_VA;
    chunk.emit(make_abc(op, call_base, func_slot, n_fixed));
    last_reg_ = call_base;
    reserve_regs_to(call_base + 1);
}

void Compiler::emit_optional_call(const std::vector<std::unique_ptr<Expr>>& args,
                                  const std::function<void(int)>& emit_callee) {
    int call_base = reg_top_;
    int argc = (int)args.size();
    int func_reg = call_base + argc;
    reg_top_ = call_base + 1;
    emit_callee(call_base); // call_base holds the callee: both the test and the result slot
    reserve_regs_to(func_reg + 1);
    // f?(args) is `if f then f(args) else nil`: JUMP_IF_FALSE jumps over the
    // arguments, which are therefore NOT evaluated when f is nil or false.
    size_t to_nil = chunk.emit_jump(Op::JUMP_IF_FALSE, call_base);
    chunk.emit(make_abc(Op::MOVE, func_reg, call_base, 0));
    for (int i = 0; i < argc; ++i) { // temporaries above func_reg
        reg_top_ = func_reg + 1;
        compile_into(*args[i], call_base + i);
    }
    reserve_regs_to(func_reg + 1);
    chunk.emit(make_abc(Op::CALL_DYN, call_base, func_reg, argc));
    size_t to_end = chunk.emit_jump(Op::JUMP);
    chunk.patch_jump(to_nil, chunk.current_pos());
    chunk.emit(make_abc(Op::LOAD_NIL, call_base, 0, 0));
    chunk.patch_jump(to_end, chunk.current_pos());
    reg_top_ = call_base + 1;
    last_reg_ = call_base;
}

void Compiler::visit(const CallExpr& e) {
    // A multi-value last argument (`...` or a call) EXPANDS, an optional call excepted.
    if (!e.optional && !e.args.empty() && is_multi_value_expr(e.args.back().get())) {
        emit_spread_call(e.args, [&](int reg) { load_name(resolve_name(e.callee), e.callee, reg); });
        return;
    }
    if (e.optional) {
        emit_optional_call(e.args, [&](int reg) { load_name(resolve_name(e.callee), e.callee, reg); });
        return;
    }

    // What the name is in this scope comes before a top-level function of the same name.
    NameRef callee = resolve_name(e.callee);
    if (const InlineFn* f = inline_target(e)) {
        int dest = alloc_reg();
        emit_inline(e, *f, dest);
        last_reg_ = dest; // after: compiling the arguments and the body moved it
        return;
    }
    auto it = callee.kind == NameRef::Global ? func_table.find(e.callee) : func_table.end();
    if (it != func_table.end()) {
        // Read BEFORE the arguments are compiled: a table that grows rehashes, and no hash table
        // here keeps its ITERATORS across that — the addresses of the values survive (node
        // storage, see scope_tables.h), the positions do not.
        FuncInfo target = it->second;
        int call_base = reg_top_;
        int argc = (int)e.args.size();
        compile_consecutive(call_base, e.args);
        if (target.is_closure) {
            int func_reg = alloc_reg();
            chunk.emit(make_abx(Op::LOAD_GLOBAL, func_reg, chunk.add_identifier(e.callee)));
            chunk.emit(make_abc(Op::CALL_DYN, call_base, func_reg, argc));
        } else {
            chunk.emit(make_abc(Op::CALL_FUNC, call_base, target.func_idx, argc));
        }
        last_reg_ = call_base;
        return;
    }

    // Builtins
    int call_base = reg_top_;
    int argc = (int)e.args.size();
    compile_consecutive(call_base, e.args);

    // Every call goes through CALL_DYN; builtins are T_BUILTIN globals. A local is called from its own register, but one
    // is reserved all the same: without arguments it is call_base, where the result lands, which the frame must count.
    int func_reg = alloc_reg();
    if (callee.kind == NameRef::Local) {
        func_reg = callee.index;
        reg_top_--;
    } else {
        load_name(callee, e.callee, func_reg);
    }
    chunk.emit(make_abc(Op::CALL_DYN, call_base, func_reg, argc));
    last_reg_ = call_base;
}

void Compiler::visit(const ExprCallExpr& e) {
    // A multi-value last argument (`...` or a call) EXPANDS, an optional call excepted.
    if (!e.optional && !e.args.empty() && is_multi_value_expr(e.args.back().get())) {
        emit_spread_call(e.args, [&](int reg) { compile_into(*e.callee, reg); });
        return;
    }
    int call_base = reg_top_;
    int argc = (int)e.args.size();

    if (e.optional) {
        emit_optional_call(e.args, [&](int reg) { compile_into(*e.callee, reg); });
        return;
    }

    // Compile args into consecutive registers
    compile_consecutive(call_base, e.args);

    // Compile callee into a temp register after args
    int func_reg = alloc_reg();
    compile_into(*e.callee, func_reg);

    chunk.emit(make_abc(Op::CALL_DYN, call_base, func_reg, argc));
    last_reg_ = call_base;
}

void Compiler::visit(const VarArgExpr&) {
    if (!in_function())
        throw std::runtime_error(sloc().str(chunk.source_files) + ": ... outside a variadic function");
    // A SINGLE value by default (the first vararg, or nil when there is none): count=1, padded
    // with nil. Multi-value consumers — a call, an array, a return, a trailing destructuring —
    // emit LOAD_VARARGS with count=0 themselves for the full expansion.
    int base = reg_top_;
    chunk.emit(make_abc(Op::LOAD_VARARGS, base, 1, 0));
    last_reg_ = base;
}

void Compiler::visit(const MapExpr& e) {
    int dest = alloc_reg();
    chunk.emit(make_abc(Op::NEW_MAP, dest, 0, 0));
    for (auto& entry : e.entries) {
        int saved = reg_top_;
        PoolIdx key_idx;
        if (const_key(*entry.key, key_idx)) {
            int val_reg = alloc_reg();
            compile_into(*entry.value, val_reg);
            chunk.emit(make_abc(Op::SET_INDEXK, dest, key_idx, val_reg));
        } else {
            int key_reg = alloc_reg();
            compile_into(*entry.key, key_reg); // a computed key
            int val_reg = alloc_reg();
            compile_into(*entry.value, val_reg);
            chunk.emit(make_abc(Op::SET_INDEX, dest, key_reg, val_reg));
        }
        reg_top_ = saved;
    }
    last_reg_ = dest;
}

void Compiler::visit(const IndexExpr& e) {
    emit_index(e, -1);
}

void Compiler::emit_index(const IndexExpr& e, int dest) {
    Value folded;
    if (fold_enum_member(e, folded)) {
        dest = dest_or_alloc(dest);
        chunk.emit(make_abx(Op::LOAD_K, dest, chunk.add_constant(folded)));
        last_reg_ = dest;
        return;
    }
    // operand_reg keeps the object's register reserved before the key is evaluated: a 0-argument call
    // leaves reg_top_ at its own result register (see f().x and f()[i]).
    int obj_r = operand_reg(*e.obj);
    Op op = Op::GET_INDEXK;
    PoolIdx key;
    if (!const_key(*e.key, key)) {
        int saved = reg_top_;
        e.key->accept(*this);
        key = last_reg_;
        reg_top_ = saved;
        op = Op::GET_INDEX;
    }
    dest = dest_or_alloc(dest);
    chunk.emit(make_abc(op, dest, obj_r, key));
    last_reg_ = dest;
}

void Compiler::visit(const ArrayExpr& e) {
    int dest = alloc_reg();
    chunk.emit(make_abc(Op::NEW_ARRAY, dest, 0, 0));
    int n = (int)e.elements.size();
    for (int i = 0; i < n; ++i) {
        const Expr* elem = e.elements[i].get();
        bool last_pos = (i == n - 1);
        // In LAST position a multi-value element expands, as in Lua: `...` to every vararg, a
        // call to all of its return values.
        if (last_pos && dynamic_cast<const VarArgExpr*>(elem)) {
            chunk.emit(make_abc(Op::ARRAY_PUSH_VARARGS, dest, 0, 0));
        } else if (last_pos && is_multi_value_call(elem)) {
            int saved = reg_top_;
            e.elements[i]->accept(*this); // k values at last_reg_.., with last_results_ = k
            chunk.emit(make_abc(Op::ARRAY_PUSH_SPREAD, dest, last_reg_, 0));
            reg_top_ = saved;
        } else {
            int saved = reg_top_;
            int val_r = alloc_reg();
            compile_into(*e.elements[i], val_r);
            chunk.emit(make_abc(Op::ARRAY_PUSH, dest, val_r, 0));
            reg_top_ = saved;
        }
    }
    last_reg_ = dest;
}

void Compiler::visit(const RangeExpr& e) {
    // Allocate dest first, then use temps above it
    int dest = alloc_reg(); // dest = reg_top_-1

    // Temps: base = dest+1 for start, base+1 for end, base+2 for step
    int base = reg_top_; // = dest+1

    // Compile start
    int start_r = base;
    reserve_regs_to(base + 1);
    compile_into(*e.start, start_r);

    // Compile end
    int end_r = base + 1;
    reserve_regs_to(base + 2);
    compile_into(*e.end, end_r);

    // Compile step if present
    bool has_step = (e.step != nullptr);
    if (has_step) {
        int step_r = base + 2;
        reserve_regs_to(base + 3);
        compile_into(*e.step, step_r);
    }

    // If open-left: adjust start = start + step_or_1
    if (!e.incl_left) {
        if (has_step) {
            chunk.emit(make_abc(Op::ADD, start_r, start_r, (base + 2)));
        } else {
            int one_r = base + 2;
            reserve_regs_to(base + 3);
            chunk.emit(make_abx(Op::LOAD_K, one_r, chunk.add_constant(Value((int64_t)1))));
            chunk.emit(make_abc(Op::ADD, start_r, start_r, one_r));
        }
    }

    // Build flags: bit0 = incl_right, bit1 = has_step
    uint64_t flags = (has_step ? k_range_has_step : 0) | (e.incl_right ? k_range_incl_right : 0);

    chunk.emit(make_abc(Op::MAKE_RANGE, dest, base, flags));

    // Restore reg_top_ to dest+1 (temps freed, dest still "live")
    reg_top_ = dest + 1;
    last_reg_ = dest;
}

void Compiler::compile_iterator_loop(const Expr& src, const std::string& var1, const std::string& var2,
                                     const std::vector<std::unique_ptr<Stmt>>& body) {
    bool two_vars = !var2.empty();
    int block = reg_top_;
    int tmp_src = block + (two_vars ? 3 : 2);
    reserve_regs_to(tmp_src + 1);

    compile_into(src, tmp_src); // src is compiled BEFORE the loop variables are scoped
    chunk.emit(make_abc(Op::MAKE_ITER, block, tmp_src, 0));
    reg_top_ = tmp_src;

    // The loop variables are scoped by aliasing them onto the registers FOR_ITER_NEXT writes
    // (block+1 is the key or primary, block+2 the value). No copy is made: the value is rewritten
    // every turn, so assigning to the variable inside the body has no effect. The bindings are
    // saved and restored, so nothing leaks past the loop.
    // The binding is made in the CURRENT scope, the loop having no scope of its own.
    ScopeTable<int>::Shadow sh1 = scopes().regs.bind_here(var1, block + 1);
    ScopeTable<int>::Shadow sh2;
    if (two_vars)
        sh2 = scopes().regs.bind_here(var2, block + 2);

    CodeAddr loop_start = chunk.current_pos();
    Op iter_op = two_vars ? Op::FOR_ITER_NEXT : Op::FOR_ITER_NEXT1;
    size_t exit_patch = chunk.emit_jump(iter_op, block);

    fn().break_patches.push_back({{}, try_depth_});
    fn().continue_patches.push_back({{}, try_depth_});
    compile_block(body);
    // End of an iteration: the loop variables and the body's locals go out of scope, so their
    // upvalues are closed and the next turn creates fresh ones — one variable per iteration.
    // `continue` jumps HERE, so it goes through the same closing.
    bool close_scope = body_carries_func(body);
    CodeAddr iter_end = chunk.current_pos();
    if (close_scope)
        close_upvals_from(block + 1);
    chunk.patch_jumps(fn().continue_patches.back().patches, iter_end);
    fn().continue_patches.pop_back();
    chunk.emit(make_bx(Op::JUMP, loop_start));

    CodeAddr exit = chunk.current_pos();
    // Exit (normal end, exhausted iterator, or `break`): the same closing, so that the last
    // iteration behaves like the others.
    if (close_scope)
        close_upvals_from(block + 1);
    chunk.patch_jump(exit_patch, exit);
    chunk.patch_jumps(fn().break_patches.back().patches, exit);
    fn().break_patches.pop_back();

    scopes().regs.unbind(sh1);
    if (two_vars)
        scopes().regs.unbind(sh2);
    reg_top_ = keep_captured_regs(body, block + (two_vars ? 3 : 2), block, reg_top_);
}

void Compiler::visit(const ForIterStmt& s) {
    note_line(s.line, s.file_idx);
    // Fast path: `for i in <range literal, inclusive on both bounds>` with one variable, which
    // covers the `for i = a, b[, step]` form. It avoids the Range object, the iterator and the
    // virtual dispatch.
    if (s.var2.empty()) {
        if (auto* r = dynamic_cast<const RangeExpr*>(s.iter_expr.get())) {
            if (r->incl_left && r->incl_right) {
                compile_numeric_for(*r, s.var1, s.body);
                return;
            }
        }
    }
    compile_iterator_loop(*s.iter_expr, s.var1, s.var2, s.body);
}

// Whether `pred` holds for `e` or for any expression under it.
template <class Pred>
static bool expr_any(const Expr& e, Pred pred) {
    if (pred(e))
        return true;
    bool found = false;
    e.for_each_child([&](const Expr& c) {
        if (!found)
            found = expr_any(c, pred);
    });
    return found;
}

// True when the expression contains a lambda, which could capture the loop variable. The
// descent goes through Expr::for_each_child, so no list of expression kinds is maintained here:
// the previous cascade of dynamic_cast answered "yes, conservatively" for anything it did not
// list, and an interpolated string was in that case — one in a loop body was enough to forbid
// recycling the loop registers, though it carries no function at all.
static bool expr_has_lambda(const Expr& e) {
    return expr_any(e, [](const Expr& n) { return dynamic_cast<const FuncExpr*>(&n) != nullptr; });
}

// True when the body is safe for aliasing the loop variable 'v' onto the control register: no
// assignment to v, no lambda, no nested control structure. Deliberately conservative, so it
// covers leaf bodies such as s += i.
static bool loop_body_alias_safe(const std::vector<std::unique_ptr<Stmt>>& body, const std::string& v) {
    std::vector<std::string> written;
    for (auto& sp : body) {
        const Stmt* s = sp.get();
        // The KINDS allowed are a deliberate guard-rail, not a shortcut: anything else — if,
        // while, for, block, try, switch, a declaration — is refused outright, which is what also
        // keeps nested loops from aliasing. What the statement WRITES is asked of the node.
        bool simple = dynamic_cast<const AssignStmt*>(s) || dynamic_cast<const MultiAssignStmt*>(s) ||
                      dynamic_cast<const VarDeclStmt*>(s) || dynamic_cast<const ExprStmt*>(s) ||
                      dynamic_cast<const ReturnStmt*>(s) || dynamic_cast<const ThrowStmt*>(s) ||
                      dynamic_cast<const IndexAssignStmt*>(s) || dynamic_cast<const BreakStmt*>(s) ||
                      dynamic_cast<const ContinueStmt*>(s);
        if (!simple)
            return false;
        written.clear();
        s->written_names(written);
        if (std::find(written.begin(), written.end(), v) != written.end())
            return false;
        if (auto* d = dynamic_cast<const VarDeclStmt*>(s))
            for (auto& n : d->names)
                if (n == v)
                    return false; // shadow
        bool lambda = false;
        s->for_each_expr([&lambda](const Expr& e) {
            if (!lambda)
                lambda = expr_has_lambda(e);
        });
        if (lambda)
            return false;
    }
    return true;
}

// True when the body contains a function or closure anywhere, recursively. It decides whether
// the loop registers can be recycled on exit: a closure may capture the loop variable's register
// through an open upvalue,
// in which case the register stays reserved so nothing overwrites it after the loop.
static bool body_has_func(const std::vector<std::unique_ptr<Stmt>>& body);
// Does this node CARRY a function directly — a declaration, or a lambda in one of its own
// expressions? DESCENDING into the sub-bodies is stmt_any's job, through
// Stmt::for_each_body, so no list of composite kinds is maintained here. Such a list is exactly
// what had left `do ... end` out, with a closure reading a recycled register.
struct HasFuncQuery : StmtQuery {
    bool result = false;
    void visit(const FuncDeclStmt&) override {
        result = true;
    }
    // A class CARRIES its methods, which are functions and can capture a variable of the
    // enclosing block through an upvalue — verified: a method declared inside a loop does read
    // the loop variable. So "yes" is the EXACT answer here, not a fallback.
    void visit(const ClassDeclStmt&) override {
        result = true;
    }
    // Switch and enum answer "yes" without looking at their expressions. That is a fallback,
    // and it is KEPT: refining it unlocks no optimization, because loop_body_alias_safe already
    // refuses to alias the loop variable as soon as a structure is nested. body_has_func only
    // drives reg_top_, hence the number of reserved registers — measured on a 10M loop
    // containing a switch: no gain at all (+0.9 %, below the code-layout noise). Do not refine
    // it again without a new measurement.
    void visit(const SwitchStmt&) override {
        result = true;
    }
    void visit(const EnumDeclStmt&) override {
        result = true;
    }
};
// Does this node CARRY a function by itself: a declaration, or a lambda in one of its own expressions?
static bool stmt_own_func(const Stmt& s) {
    HasFuncQuery q;
    s.accept(q);
    if (q.result)
        return true;
    bool found = false;
    // Its OWN expressions: a lambda written in any of them captures like a declaration. Asked of
    // the node (Stmt::for_each_expr) instead of the eleven visit methods that used to enumerate
    // s.value, s.values, s.key, s.targets… by hand — a list where a new node, or a new expression
    // field on an existing one, was missed in SILENCE, and a false "no function here" recycles a
    // register still held by an open upvalue.
    s.for_each_expr([&found](const Expr& e) {
        if (!found)
            found = expr_has_lambda(e);
    });
    return found;
}

// The body of a function or class declaration belongs to ANOTHER function.
static bool is_func_boundary(const Stmt& s) {
    return dynamic_cast<const FuncDeclStmt*>(&s) || dynamic_cast<const ClassDeclStmt*>(&s);
}

// Is `hit` true of this statement or of one nested in its bodies? A declaration is a boundary and is never entered.
template <typename Pred>
static bool stmt_any(const Stmt& s, Pred hit);

template <typename Pred>
static bool body_any(const std::vector<std::unique_ptr<Stmt>>& body, Pred hit) {
    for (auto& s : body)
        if (stmt_any(*s, hit))
            return true;
    return false;
}

template <typename Pred>
static bool stmt_any(const Stmt& s, Pred hit) {
    if (hit(s))
        return true;
    if (is_func_boundary(s))
        return false;
    bool found = false;
    s.for_each_body([&](const std::vector<std::unique_ptr<Stmt>>& sub) {
        if (!found)
            found = body_any(sub, hit);
    });
    return found;
}

static bool body_has_func(const std::vector<std::unique_ptr<Stmt>>& body) {
    return body_any(body, stmt_own_func);
}
static bool body_has_loop(const std::vector<std::unique_ptr<Stmt>>& body) {
    return body_any(body, [](const Stmt& s) {
        return dynamic_cast<const WhileStmt*>(&s) || dynamic_cast<const ForIterStmt*>(&s);
    });
}

// Whether `hit` holds for a name the code reads or writes AS A VARIABLE (variable_name, ast.h), nested functions,
// lambdas and classes included: these are the names resolve_upvalue is asked about, so one of them naming a variable
// of an enclosing function is the only way a function becomes a closure.
template <typename Hit>
static bool names_any(const std::vector<std::unique_ptr<Stmt>>& body, Hit hit) {
    auto named = [&](const Expr& n) {
        if (const std::string* name = n.variable_name())
            return hit(*name);
        auto* f = dynamic_cast<const FuncExpr*>(&n); // its body is statements, not a child expression
        return f != nullptr && names_any(f->body, hit);
    };
    for (auto& s : body) {
        const std::string* name = s->variable_name();
        if (name != nullptr && hit(*name))
            return true;
        bool found = false;
        s->for_each_expr([&](const Expr& e) { found = found || expr_any(e, named); });
        s->for_each_body([&](const std::vector<std::unique_ptr<Stmt>>& sub) { found = found || names_any(sub, hit); });
        if (found)
            return true;
    }
    return false;
}

// Whether the body of a global function about to be compiled MAY capture a variable: it names a local of the top
// level, shadowed or not. Asked before the body is compiled, when the upvalues are not known yet. Only the top level
// can enclose such a function — anywhere else a `func` gets a local register — and the top level has no upvalues.
bool Compiler::may_capture(const std::vector<std::unique_ptr<Stmt>>& body) const {
    const ScopeTables& top = fn_stack_.front().scopes;
    if (top.regs.empty())
        return false;
    return names_any(body, [&](const std::string& name) { return top.regs.contains(name); });
}

// The variables that a function declared in `body` rebinds, at any depth (Stmt::written_names): only through one of
// them can a closure change a local of the body while other code of the body runs. Outside every function, a sub-body
// that carries none (body_carries_func, memoized) is skipped.
void Compiler::collect_closure_writes(const std::vector<std::unique_ptr<Stmt>>& body, NameSet& out, bool inside) {
    std::vector<std::string> names;
    for (auto& s : body) {
        if (inside) {
            names.clear();
            s->written_names(names);
            out.insert(names.begin(), names.end());
        }
        s->for_each_expr([&](const Expr& e) {
            expr_any(e, [&](const Expr& n) {
                if (auto* f = dynamic_cast<const FuncExpr*>(&n))
                    collect_closure_writes(f->body, out, true);
                return false;
            });
        });
        bool sub_inside = inside || is_func_boundary(*s);
        s->for_each_body([&](const std::vector<std::unique_ptr<Stmt>>& sub) {
            if (sub_inside || body_carries_func(sub))
                collect_closure_writes(sub, out, sub_inside);
        });
    }
}

// Computed on first use, as most functions inline nothing.
const NameSet& Compiler::closure_writes() {
    FuncFrame& f = fn();
    if (!f.closure_writes) {
        f.closure_writes.emplace();
        collect_closure_writes(*f.body, *f.closure_writes, false);
    }
    return *f.closure_writes;
}

// The top-level functions that can be inlined (see InlineFn), among those certain to be declared (collect_globals:
// the top level and the BlockStmt of an import, a `func` in any other block being a local). A name declared twice
// anywhere — two `func`, a func and a class or a variable — is left alone rather than reasoned about.
void Compiler::collect_inlinable(const std::vector<const FuncDeclStmt*>& candidates, const NameMap<int>& decls) {
    for (const FuncDeclStmt* f : candidates) {
        if (f->variadic || f->body.size() != 1 || decls.find(f->name)->second != 1) // the walk counted f itself
            continue;
        if (std::any_of(f->defaults.begin(), f->defaults.end(), [](auto& d) { return d != nullptr; }))
            continue;
        auto* ret = dynamic_cast<const ReturnStmt*>(f->body[0].get());
        if (ret == nullptr || ret->spread_varargs || ret->values.size() != 1)
            continue;
        const Expr& value = *ret->values[0];
        if (is_call_node(&value) || expr_has_lambda(value) ||
            expr_any(value, [](const Expr& n) { return dynamic_cast<const VarArgExpr*>(&n) != nullptr; }))
            continue;
        InlineFn fn{f, ret, {}};
        names_any(f->body, [&](const std::string& name) {
            if (std::find(f->params.begin(), f->params.end(), name) == f->params.end())
                fn.free.insert(name);
            return false;
        });
        inlinable_.emplace(f->name, std::move(fn));
    }
}

// Whether `name` means something else here than a global: a local of any enclosing function (declared or pending),
// a const, an import alias, or an upvalue already made. Asked without creating an upvalue, as resolve_upvalue would.
bool Compiler::bound_at_site(const std::string& name) const {
    for (const FuncFrame& f : fn_stack_) {
        if (f.scopes.binds(name) || f.upvals.count(name) != 0)
            return true;
    }
    return false;
}

const Compiler::InlineFn* Compiler::inline_target(const CallExpr& e) const {
    if (inlinable_.empty() || e.optional)
        return nullptr;
    // A call compiled before the declaration may run before it too, and must then fail as a call does: `undefined`.
    if (func_table.count(e.callee) == 0)
        return nullptr;
    auto it = inlinable_.find(e.callee);
    if (it == inlinable_.end())
        return nullptr;
    const InlineFn& f = it->second;
    if (e.args.size() != f.decl->params.size() || inlining_.size() >= 4 ||
        std::find(inlining_.begin(), inlining_.end(), &f) != inlining_.end())
        return nullptr;
    if (!e.args.empty() && is_multi_value_expr(e.args.back().get()))
        return nullptr; // the call expands its last argument: the spread path, not this one
    if (bound_at_site(e.callee))
        return nullptr;
    for (auto& n : f.free)
        if (bound_at_site(n))
            return nullptr;
    return &f;
}

// The arguments are evaluated in order, each once, and the parameter names are bound to them for the time of the body,
// whose last operation writes `dest` itself. A local argument is not copied when no closure can write it (see
// closure_writes): the parameter reads its register. The body keeps the LINE of its own `return`, so an error
// raised in it is reported where it is written, as it was when the function was called.
void Compiler::emit_inline(const CallExpr& e, const InlineFn& f, int dest) {
    int saved_top = reg_top_;
    std::vector<int> param_regs;
    for (auto& arg : e.args) {
        auto* var = dynamic_cast<const VarExpr*>(arg.get());
        const int* local = var != nullptr ? scopes().regs.find(var->name) : nullptr;
        if (local != nullptr && closure_writes().count(var->name) == 0) {
            param_regs.push_back(*local);
            continue;
        }
        int r = alloc_reg();
        compile_into(*arg, r, true);
        param_regs.push_back(r);
    }
    int saved_line = current_line_;
    int saved_file = current_file_idx_;
    inlining_.push_back(&f);
    {
        ScopeGuard guard(scopes());
        for (size_t i = 0; i < f.decl->params.size(); ++i)
            scopes().regs.set(f.decl->params[i], param_regs[i]);
        note_line(f.ret->line, f.ret->file_idx);
        CodeAddr start = chunk.current_pos();
        compile_into(*f.ret->values[0], dest);
        chunk.inlined_calls.push_back(
            {f.decl->name, start, (CodeAddr)chunk.current_pos(), {(uint16_t)saved_file, (uint16_t)saved_line}});
    }
    inlining_.pop_back();
    note_line(saved_line, saved_file);
    reg_top_ = saved_top;
}

void Compiler::compile_numeric_for(const RangeExpr& r, const std::string& var1,
                                   const std::vector<std::unique_ptr<Stmt>>& body) {
    int ctl = reg_top_; // ctl, ctl+1, ctl+2 = i, limit, step
    reserve_regs_to(ctl + 3);

    // Bounds are compiled BEFORE i is scoped, so that `for i = i, …` reads the outer i.
    compile_into(*r.start, ctl);
    compile_into(*r.end, ctl + 1);
    if (r.step)
        compile_into(*r.step, ctl + 2);
    else
        chunk.emit(make_abx(Op::LOAD_K, (ctl + 2), chunk.add_constant(Value((int64_t)1))));
    reg_top_ = ctl + 3;

    // The loop variable is scoped. When the body never writes i it is aliased onto ctl, with no
    // copy; otherwise it gets its own register and a copy each turn, so the body can modify i
    // without touching the counter — an assignment with no effect. The binding is restored on
    // exit, so nothing leaks past the loop.
    bool can_alias = loop_body_alias_safe(body, var1);
    int var_reg = ctl;
    if (!can_alias) {
        var_reg = reg_top_++;
        bump_reg_count();
    }
    // As in the iterator loop: bound in the current scope, the loop having none of its own.
    ScopeTable<int>::Shadow shadow = scopes().regs.bind_here(var1, var_reg);

    size_t prep = chunk.emit_jump(Op::FOR_PREP, ctl); // Bx is the exit for an empty loop, patched later

    CodeAddr body_addr = chunk.current_pos(); // FOR_PREP falls through to here when the loop is not empty
    if (!can_alias)
        chunk.emit(make_abc(Op::MOVE, var_reg, ctl, 0));

    fn().break_patches.push_back({{}, try_depth_});
    fn().continue_patches.push_back({{}, try_depth_});
    compile_block(body);

    // End of an iteration: close the upvalues of the body's scope, as in the iterator loop.
    // Closing does not modify the registers, so FOR_LOOP finds its counter intact.
    bool close_scope = body_carries_func(body);
    CodeAddr loop_addr = chunk.current_pos();
    if (close_scope)
        close_upvals_from(var_reg);
    chunk.patch_jumps(fn().continue_patches.back().patches, loop_addr);
    fn().continue_patches.pop_back();
    chunk.emit(make_abx(Op::FOR_LOOP, ctl, body_addr));

    CodeAddr exit_addr = chunk.current_pos();
    if (close_scope)
        close_upvals_from(var_reg);
    chunk.patch_jump(prep, exit_addr); // FOR_PREP jumps here when the loop is empty
    chunk.patch_jumps(fn().break_patches.back().patches, exit_addr);
    fn().break_patches.pop_back();

    scopes().regs.unbind(shadow);
    // Register recycling: when a closure in the body captures i we keep its register reserved,
    // otherwise it would be overwritten after the loop and the upvalue would be corrupted.
    // Do NOT drop below what compile_block reserved for the body's LOCALS, which a closure can
    // capture too: handing those back as temporaries overwrote their value under an upvalue that
    // was still open.
    reg_top_ = keep_captured_regs(body, var_reg + 1, ctl, reg_top_);
}

// A visible write to an enum is refused at compile time, which lets the message name both the
// enumeration and the element. The VM still catches the indirect paths (an alias, a computed key)
// with a generic message. A local of the same name shadows the enum.
void Compiler::reject_enum_write(const std::string& obj_name, const Expr* obj_expr, const std::string& field, int line,
                                 int file_idx) {
    if (enum_names_.empty())
        return; // no enum in the program, so nothing to check
    const std::string* name = &obj_name;
    if (obj_expr) {
        auto* ve = dynamic_cast<const VarExpr*>(obj_expr);
        if (!ve)
            return; // a chained target (a.b[k]): the object written is not the enum itself
        name = &ve->name;
    }
    if (!enum_names_.count(*name) || resolve_name(*name).kind != NameRef::Global)
        return;
    throw std::runtime_error(where(line, file_idx) + ": cannot modify enum '" + *name + "'" +
                             (field.empty() ? "" : " element '" + field + "'"));
}

// Whether evaluating `e` can run script code, which could change a local that a closure captured. Such an
// expression is evaluated AFTER the operands to its left have been read, so a bare local to its left must be
// copied first (any other operand already lands in a temporary, at its place in the order).
static bool runs_script_code(const Expr& e) {
    // (an operator or a `__str` reached through a piece of text can too, but so can any `a + b`)
    return expr_any(e, [](const Expr& n) {
        return dynamic_cast<const CallExpr*>(&n) || dynamic_cast<const MethodCallExpr*>(&n) ||
               dynamic_cast<const ExprCallExpr*>(&n) || dynamic_cast<const FuncExpr*>(&n);
    });
}

// An expression as an OPERAND: a named local answers with its own register, so no MOVE copies it
// (and retains, then releases, the array or map it holds); anything else lands in a temporary.
// The register is kept alive until the caller is done with it.
int Compiler::operand_reg(const Expr& e) {
    e.accept(*this);
    int r = last_reg_;
    if (reg_top_ <= r)
        reserve_regs_to(r + 1);
    return r;
}

void Compiler::visit(const IndexAssignStmt& s) {
    note_line(s.line, s.file_idx);
    int saved = reg_top_;

    {
        auto* key_lit = dynamic_cast<const StringExpr*>(s.key.get());
        reject_enum_write(s.obj, s.obj_expr.get(), key_lit ? key_lit->value : std::string(), s.line, s.file_idx);
    }

    // A bare local is read in place, unless code on its right could change it first: `arr[i] = f()` with f
    // changing the captured i stores at the i of BEFORE the call.
    const bool value_runs = runs_script_code(*s.value);
    auto read_before = [&](const Expr& e, bool later_runs_code) {
        if (later_runs_code && dynamic_cast<const VarExpr*>(&e)) {
            int r = alloc_reg();
            compile_into(e, r);
            return r;
        }
        return operand_reg(e);
    };

    // Load the container (map or array) to index.
    int obj_r;
    if (s.obj_expr) {
        // Chained target (a.b.c, a[i][j]…): the container is an expression, evaluated into a
        // register. Maps and arrays being ref-counted, the SET_INDEX that follows does mutate the
        // original object.
        obj_r = read_before(*s.obj_expr, value_runs || runs_script_code(*s.key));
    } else {
        obj_r = named_container(s.obj, s);
    }

    // The key is a pool constant when the source writes a literal: the three accesses below then
    // read it from there, and `key_r` stays unused.
    PoolIdx key_idx;
    bool key_const = const_key(*s.key, key_idx);
    int key_r = key_const ? 0 : read_before(*s.key, value_runs);
    auto get_at = [&](int dest) {
        chunk.emit(key_const ? make_abc(Op::GET_INDEXK, dest, obj_r, key_idx) : make_abc(Op::GET_INDEX, dest, obj_r, key_r));
    };
    auto set_at = [&](int val_r) {
        chunk.emit(key_const ? make_abc(Op::SET_INDEXK, obj_r, key_idx, val_r) : make_abc(Op::SET_INDEX, obj_r, key_r, val_r));
    };

    if (s.op == TokenType::EQUALS) {
        set_at(operand_reg(*s.value));
    } else {
        // Compound assignment: get current, apply op, store back
        int cur_r = alloc_reg();
        get_at(cur_r);
        Op op = token_to_op(s.op);
        PoolIdx rhs;
        if (!const_operand(op, *s.value, rhs)) {
            rhs = alloc_reg();
            compile_into(*s.value, rhs);
        }
        int result_r = alloc_reg();
        bump_reg_count();
        chunk.emit(make_abc(op, result_r, cur_r, rhs));
        set_at(result_r);
    }
    reg_top_ = saved;
}

// The variable that holds the container of an indexed write, in a register: its own when it has one.
int Compiler::named_container(const std::string& name, const Stmt& at) {
    NameRef ref = resolve_target(name, at);
    if (ref.kind == NameRef::Local)
        return ref.index;
    int r = alloc_reg();
    load_name(ref, name, r);
    return r;
}

// The container of an indexed write, in a register: a named variable keeps its own register, any
// other expression is compiled into a temporary. Maps and arrays being ref-counted, the SET_INDEX
// that follows does mutate the original object.
int Compiler::emit_container(const Expr& obj, const Stmt& at) {
    if (auto* ve = dynamic_cast<const VarExpr*>(&obj))
        return named_container(ve->name, at);
    int r = alloc_reg();
    compile_into(obj, r);
    return r;
}

void Compiler::visit(const MultiAssignStmt& s) {
    note_line(s.line, s.file_idx);
    int saved = reg_top_;

    // Evaluate every right-hand side into consecutive temporaries.
    int base = reg_top_;
    int n = (int)s.values.size();
    int n_targets = (int)s.targets.size();
    // Multi-return, taking the SAME path as `var a, b = f()` (visit(VarDeclStmt)): the VM leaves
    // the k return values from `base` on, and SPREAD_RESULTS nils the targets beyond k. Without
    // this path only one value was counted, so the later targets read neighbouring temporaries
    // and the values came out SHIFTED — `a, b, c = f()` gave 1, 1, 2 for a 1, 2, 3 return.
    if (n_targets > 1 && n == 1 && is_multi_value_expr(s.values[0].get())) {
        if (dynamic_cast<const VarArgExpr*>(s.values[0].get())) {
            chunk.emit(make_abc(Op::LOAD_VARARGS, base, n_targets, 0));
        } else {
            s.values[0]->accept(*this);
            base = last_reg_; // read the values where they landed
        }
        keep_regs_counted(base + n_targets);
        chunk.emit(make_abc(Op::SPREAD_RESULTS, base, n_targets, 0));
        reg_top_ = base + n_targets;
        n = n_targets; // each target now has its value at base+i
    } else {
        for (int i = 0; i < n; ++i) {
            int r = alloc_reg();
            compile_into(*s.values[i], r);
        }
    }

    // Assign each target from its temporary, or nil when there are fewer values than targets.
    // A target is a VarExpr or an IndexExpr of any depth — the same lvalue the single assignment
    // recognises, so `a.b.c, x = 1, 2` works exactly as `a.b.c = 1` does.
    for (int i = 0; i < n_targets; ++i) {
        int val_r = base + i;
        if (i >= n) {
            // A fresh temporary is NOT nil: evaluating the values may have left anything there (`x, y = m.k.j` gave y
            // the map `m.k`).
            val_r = alloc_reg();
            chunk.emit(make_abc(Op::LOAD_NIL, val_r, 0, 0));
        }
        const Expr* target = s.targets[i].get();

        if (auto* ve = dynamic_cast<const VarExpr*>(target)) {
            store_name(resolve_target(ve->name, s), ve->name, val_r);
            continue;
        }
        auto* ie = dynamic_cast<const IndexExpr*>(target);
        // The container of the LAST indexing is what gets written, so an enum is judged on it.
        auto* base_var = dynamic_cast<const VarExpr*>(ie->obj.get());
        auto* key_lit = dynamic_cast<const StringExpr*>(ie->key.get());
        reject_enum_write(base_var ? base_var->name : std::string(), base_var ? nullptr : ie->obj.get(),
                          key_lit ? key_lit->value : std::string(), s.line, s.file_idx);
        int obj_r = emit_container(*ie->obj, s);
        int key_r = alloc_reg();
        compile_into(*ie->key, key_r);
        chunk.emit(make_abc(Op::SET_INDEX, obj_r, key_r, val_r));
    }

    reg_top_ = saved;
}

void Compiler::visit(const BlockStmt& s) {
    for (auto& stmt : s.stmts)
        compile_stmt(*stmt);
}

void Compiler::visit(const DoStmt& s) {
    compile_block(s.body);
}

// Compiles a method, with an implicit 'self' in R[0]. The body is compiled under the bare name, which tells a
// constructor; the disassembler shows it under the qualified one.
FuncIdx Compiler::compile_method_func(const std::string& class_name, const FuncDeclStmt& s) {
    FuncIdx idx =
        compile_func_body(s.name, s.params, s.defaults, s.body, s.variadic, s.is_static, !s.is_static, s.sloc());
    chunk.func_debug[idx].name = class_name + "." + s.name;
    return idx;
}

void Compiler::visit(const ClassDeclStmt& s) {
    note_line(s.line, s.file_idx);
    int saved = reg_top_;

    // Create the class value (T_CLASS, an empty map) with its name and, for `extends`, its parent, which is loaded into
    // the destination first. The name and the parent are not entries of the class: no script reads or writes them
    // (cf. Map::proto). Bx is the constant of the name shifted by one, its low bit telling that a parent is there.
    int dest = alloc_reg();
    bool has_parent = !s.parent.empty();
    if (has_parent)
        chunk.emit(make_abx(Op::LOAD_GLOBAL, dest, chunk.add_identifier(s.parent)));
    uint32_t name_k = chunk.add_constant(Value(s.name));
    if (name_k > (k_max_pool >> 1))
        throw std::runtime_error("compile: too many constants (max " + std::to_string(k_max_pool >> 1) + ")");
    chunk.emit(make_abx(Op::NEW_CLASS, dest, ((uint64_t)name_k << 1) | (has_parent ? 1 : 0)));
    reg_top_ = dest + 1;

    // 'super' inside those methods resolves through the LEXICAL parent class.
    std::string saved_parent = current_class_parent_;
    current_class_parent_ = s.parent;

    // Compile each method and store it in the class map.
    for (auto& method : s.methods) {
        // 'static' is forbidden on init and on the meta-methods: those calls — the constructor,
        // the operators — inject self by construction, so a static member there would silently
        // shift the arguments.
        if (method->is_static) {
            if (is_ctor_name(method->name))
                throw std::runtime_error(method->sloc().str(chunk.source_files) +
                                         ": 'init' cannot be static (a constructor always has 'self')");
            if (method->name.size() >= 2 && method->name[0] == '_' && method->name[1] == '_')
                throw std::runtime_error(method->sloc().str(chunk.source_files) + ": metamethod '" + method->name +
                                         "' cannot be static (operators always have 'self')");
        }
        FuncIdx func_idx = compile_method_func(s.name, *method);
        bool has_upvals = !chunk.funcs[func_idx].upvals.empty();

        int func_r = alloc_reg(), key_r = alloc_reg();
        if (has_upvals)
            chunk.emit(make_abx(Op::MAKE_CLOSURE, func_r, func_idx));
        else
            chunk.emit(make_abx(Op::LOAD_FUNC, func_r, func_idx));
        chunk.emit(make_abx(Op::LOAD_K, key_r, chunk.add_constant(Value(method->name))));
        chunk.emit(make_abc(Op::SET_INDEX, dest, key_r, func_r));
        reg_top_ = dest + 1;
    }

    current_class_parent_ = saved_parent;

    // Store the class as a global. The name is already in declared_globals_ through the
    // collect_globals pre-scan, which stays the single source of truth.
    chunk.emit(make_abx(Op::STORE_GLOBAL, dest, chunk.add_identifier(s.name)));

    reg_top_ = saved;
}

// NEW_MAP, one (key, value) pair per element, SEAL_ENUM, then storage: a global
// for `enum Name`, or SET_INDEX on the target map for `enum a.b`. The sealing comes
// after the filling, which itself goes through SET_INDEX.
void Compiler::visit(const EnumDeclStmt& s) {
    note_line(s.line, s.file_idx);
    int saved = reg_top_;
    int dest = alloc_reg();
    chunk.emit(make_abc(Op::NEW_MAP, dest, 0, 0));

    for (auto& it : s.items) {
        int item_saved = reg_top_;
        int key_r = alloc_reg();
        chunk.emit(make_abx(Op::LOAD_K, key_r, chunk.add_constant(Value(it.name))));
        int val_r = alloc_reg();
        compile_into(*it.value, val_r);
        chunk.emit(make_abc(Op::SET_INDEX, dest, key_r, val_r));
        reg_top_ = item_saved;
    }

    chunk.emit(make_abc(Op::SEAL_ENUM, dest, 0, 0));

    // Record the members whose value is a literal, so later code reads them as constants. Per
    // MEMBER and not per enum: an enum holding an array or a function keeps a real lookup for
    // those, and folds the rest.
    if (!s.obj_expr && foldable_enums_.count(s.name) != 0) {
        auto& members = enum_consts_[s.name];
        for (auto& it : s.items) {
            Value v;
            if (literal_value(*it.value, v))
                members[it.name] = v;
        }
    }

    if (!s.obj_expr) {
        // The name is already in declared_globals_ AND enum_names_ from the collect_globals pass.
        chunk.emit(make_abx(Op::STORE_GLOBAL, dest, chunk.add_identifier(s.name)));
    } else {
        int obj_r = alloc_reg();
        compile_into(*s.obj_expr, obj_r);
        int key_r = alloc_reg();
        chunk.emit(make_abx(Op::LOAD_K, key_r, chunk.add_constant(Value(s.name))));
        chunk.emit(make_abc(Op::SET_INDEX, obj_r, key_r, dest));
    }

    reg_top_ = saved;
}

// Layout: R[call_base] is the method, R[call_base+1] the receiver, R[call_base+2..] the arguments, and the result
// lands at call_base+1. The receiver takes `self` far more often than not, and then the callee's frame starts at
// call_base+1 with every argument already in place; only a call that does not inject self (a module function)
// shifts its arguments down by one, over the receiver.
void Compiler::visit(const MethodCallExpr& e) {
    int call_base = reg_top_;
    int argc = (int)e.args.size();
    int recv_r = call_base + 1;

    if (e.is_super) {
        // self lives in scopes().regs["self"] and is copied to recv_r. Outside a method 'self'
        // does not exist, hence a clean diagnostic instead of a map::at crash.
        const int* self_it = scopes().regs.find("self");
        if (self_it == nullptr)
            throw std::runtime_error(sloc().str(chunk.source_files) + ": 'super' can only be used inside a method");
        // The parent class is fixed LEXICALLY — the class where the method is defined — rather
        // than through the class of self and its parent: otherwise B.m() running on a C instance would
        // always land back on B, an infinite recursion in a hierarchy of three levels or more.
        if (current_class_parent_.empty())
            throw std::runtime_error(sloc().str(chunk.source_files) + ": 'super': the current class has no parent");
        reserve_regs_to(call_base + 2);
        chunk.emit(make_abc(Op::MOVE, recv_r, *self_it, 0));
        int tmp = alloc_reg(); // the lexically enclosing parent class (a global)
        chunk.emit(make_abx(Op::LOAD_GLOBAL, tmp, chunk.add_identifier(current_class_parent_)));
        emit_get_member(call_base, tmp, e.method);
        reg_top_ = call_base + 2;
    } else {
        // The receiver is evaluated first, then the method looked up: the order of a written `obj.m`.
        // A receiver that is itself a method call is compiled at THIS call base, so its result lands on
        // recv_r with no MOVE: `o.a().b()` chains without a copy per link.
        if (dynamic_cast<const MethodCallExpr*>(e.receiver.get()))
            e.receiver->accept(*this);
        else
            compile_into(*e.receiver, recv_r, true);
        reserve_regs_to(call_base + 2);
        emit_get_member(call_base, recv_r, e.method);
    }

    // obj.m?() is `if m then m(args) else nil`: JUMP_IF_FALSE jumps BEFORE the arguments,
    // when the method (R[call_base]) is nil or false, the arguments are not evaluated.
    size_t skip = 0;
    if (e.optional)
        skip = chunk.emit_jump(Op::JUMP_IF_FALSE, call_base);

    // A multi-value LAST argument EXPANDS, exactly as on a plain call: `...` to every vararg, a
    // call to all of its return values. This used to be the one place the rule did not hold —
    // `obj.m(...)` was adjusted to a single value, silently — and the layout is why: an expansion
    // rides on CALL_VA, which calls a VALUE, while only a method call can decide whether the
    // receiver takes `self`. So CALL_METHOD keeps that decision and learns the tail's MODE in its
    // free B field: 1 for `...`, 2 for a call, C staying the FIXED count. An optional call is
    // excluded here as it is there, its arguments having to stay unevaluated.
    if (!e.optional && !e.args.empty() && is_multi_value_expr(e.args.back().get())) {
        int n_fixed = argc - 1;
        compile_consecutive(call_base + 2, e.args, n_fixed);
        bool is_vararg = emit_multi_tail(e.args, call_base + 2 + n_fixed);
        // The fixed slots are reserved, receiver and method included, so the block the VM lays its
        // arguments in is part of this frame's count.
        reserve_regs_to(call_base + 2 + n_fixed);
        chunk.emit(make_abc(Op::CALL_METHOD, call_base, is_vararg ? 1 : 2, n_fixed));
        reg_top_ = recv_r + 1;
        last_reg_ = recv_r;
        return;
    }

    // R[call_base+2..argc+1] = args
    compile_consecutive(call_base + 2, e.args);

    chunk.emit(make_abc(Op::CALL_METHOD, call_base, 0, argc));
    if (e.optional) {
        size_t end = chunk.emit_jump(Op::JUMP);              // jumps over the LOAD_NIL
        chunk.patch_jump(skip, chunk.current_pos());         // the jump target: a nil method
        chunk.emit(make_abc(Op::LOAD_NIL, recv_r, 0, 0)); // a nil result
        chunk.patch_jump(end, chunk.current_pos());
    }
    last_reg_ = recv_r;
}
