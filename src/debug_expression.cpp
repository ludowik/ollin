#include "debug_expression.h"
#include "ast.h"
#include "lexer.h"
#include "parser.h"
#include "vm.h"
#include <cmath>
#include <stdexcept>

[[noreturn]] static void refuse(const std::string& why) {
    throw std::runtime_error(why);
}

// `score = 3`, where a comparison is meant.
static bool assigns(const std::string& text) {
    static const std::string before = "=<>!~+-*/%";
    for (size_t i = 0; i < text.size(); ++i)
        if (text[i] == '=' && (i == 0 || before.find(text[i - 1]) == std::string::npos) &&
            (i + 1 == text.size() || text[i + 1] != '='))
            return true;
    return false;
}

Expression::Expression(const std::string& text) {
    try {
        Program program = Parser(Lexer("if " + text + "\nthen end", "").tokenize()).parse();
        auto* test = program.stmts.size() == 1 ? dynamic_cast<IfStmt*>(program.stmts[0].get()) : nullptr;
        if (!test || !test->then_body.empty())
            refuse("this is not one expression");
        expr_ = std::move(test->cond);
    } catch (const std::runtime_error& e) {
        const std::string message = e.what();
        const size_t place = message.find(": "); // the line, in a text that has only one
        error_ = assigns(text)                ? "a comparison is written =="
                 : place == std::string::npos ? message
                                              : message.substr(place + 2);
    }
}

static double as_number(const Value& v) {
    if (!v.is_number())
        refuse(std::string("a number is needed, not ") + v.type_name());
    return v.as_num();
}

static bool is_object(const Value& v) {
    return v.is_map() && !v.class_of().is_nil();
}

static Value arithmetic(char op, const Value& a, const Value& b) {
    if (op == '+' && (a.is_string() || b.is_string())) {
        if (is_object(a) || is_object(b)) // its text may come from __str
            refuse("an object cannot be joined to a text here");
        return Value(value_to_string_plain(a) + value_to_string_plain(b));
    }
    const bool integers = a.is_integer() && b.is_integer();
    const double x = as_number(a), y = as_number(b);
    if ((op == '/' || op == 'q' || op == '%') && y == 0)
        refuse("division by zero");
    switch (op) {
    case '+':
        return integers ? Value(wrap_add(a.as_int(), b.as_int())) : Value(x + y);
    case '-':
        return integers ? Value(wrap_sub(a.as_int(), b.as_int())) : Value(x - y);
    case '*':
        return integers ? Value(wrap_mul(a.as_int(), b.as_int())) : Value(x * y);
    case '/':
        return Value(x / y);
    case 'q':
        if (integers && b.as_int() != -1) {
            const int64_t q = a.as_int() / b.as_int();
            return Value((a.as_int() ^ b.as_int()) < 0 && q * b.as_int() != a.as_int() ? q - 1 : q);
        }
        return integers ? Value(wrap_sub(0, a.as_int())) : Value(std::floor(x / y));
    case '%':
        if (integers)
            return Value(b.as_int() == -1 ? (int64_t)0 : a.as_int() % b.as_int());
        return Value(std::fmod(x, y));
    default:
        refuse("this operator cannot be used here");
    }
}

static bool compare(char op, const Value& a, const Value& b) {
    if (op == '=' || op == 'N')
        return debug_equal(a, b) == (op == '=');
    if (a.is_string() && b.is_string()) {
        const int order = a.as_string().compare(b.as_string());
        return op == '<' ? order < 0 : op == '>' ? order > 0 : op == 'L' ? order <= 0 : order >= 0;
    }
    if (a.is_integer() && b.is_integer()) {
        const int64_t x = a.as_int(), y = b.as_int();
        return op == '<' ? x < y : op == '>' ? x > y : op == 'L' ? x <= y : x >= y;
    }
    const double x = as_number(a), y = as_number(b);
    return op == '<' ? x < y : op == '>' ? x > y : op == 'L' ? x <= y : x >= y;
}

static bool is_comparison(char op) {
    return op == '=' || op == 'N' || op == '<' || op == '>' || op == 'L' || op == 'G';
}

static Value element(const Value& container, const Value& key) {
    if (container.is_array() && !key.is_string()) {
        if (!key.is_integer())
            refuse("an array index must be an integer");
        return container.array_get(key.as_int());
    }
    if (container.is_map() || container.is_class())
        return debug_field(container, key);
    refuse(std::string("cannot index ") + container.type_name() +
           (key.is_string() ? " with field '" + key.as_string() + "'" : ""));
}

static Value eval(const Expr& e, const Expression::Lookup& lookup) {
    if (auto* n = dynamic_cast<const NumberExpr*>(&e))
        return n->is_integer ? Value(n->ival) : num_value(n->value);
    if (auto* s = dynamic_cast<const StringExpr*>(&e))
        return Value(s->value);
    if (auto* b = dynamic_cast<const BoolExpr*>(&e))
        return Value::make_bool(b->value);
    if (dynamic_cast<const NilExpr*>(&e))
        return Value{};
    if (auto* v = dynamic_cast<const VarExpr*>(&e)) {
        const Value* found = lookup(v->name);
        if (!found)
            refuse("no variable '" + v->name + "' here");
        return *found;
    }
    if (auto* i = dynamic_cast<const IndexExpr*>(&e)) {
        const Value container = eval(*i->obj, lookup);
        return element(container, eval(*i->key, lookup));
    }
    if (auto* u = dynamic_cast<const UnaryExpr*>(&e)) {
        const Value v = eval(*u->operand, lookup);
        if (u->op == '!')
            return Value::make_bool(is_falsy(v));
        if (u->op == '#')
            return debug_length(v);
        return arithmetic(u->op, Value((int64_t)0), v);
    }
    if (auto* b = dynamic_cast<const BinaryExpr*>(&e)) {
        const Value left = eval(*b->left, lookup);
        if (b->op == '&')
            return is_falsy(left) ? left : eval(*b->right, lookup);
        if (b->op == '|')
            return is_falsy(left) ? eval(*b->right, lookup) : left;
        const Value right = eval(*b->right, lookup);
        return is_comparison(b->op) ? Value::make_bool(compare(b->op, left, right)) : arithmetic(b->op, left, right);
    }
    if (auto* c = dynamic_cast<const ChainedCompareExpr*>(&e)) {
        Value left = eval(*c->operands[0], lookup);
        for (size_t i = 0; i < c->ops.size(); ++i) {
            Value right = eval(*c->operands[i + 1], lookup);
            if (!compare(c->ops[i], left, right))
                return Value::make_bool(false);
            left = std::move(right);
        }
        return Value::make_bool(true);
    }
    if (dynamic_cast<const CallExpr*>(&e) || dynamic_cast<const ExprCallExpr*>(&e) ||
        dynamic_cast<const MethodCallExpr*>(&e))
        refuse("a function cannot be called here");
    refuse("only variables, numbers, texts and operators can be used here");
}

Value Expression::value(const Lookup& lookup) const {
    if (!error_.empty())
        refuse(error_);
    return eval(*expr_, lookup);
}
