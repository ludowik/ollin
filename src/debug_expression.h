#pragma once
#include "value.h"
#include <functional>
#include <memory>
#include <string>

struct Expr;

// What the user of the debugger writes: the condition of a breakpoint, or an expression to watch. It is computed here
// rather than compiled into the program: it may change while the program is stopped, and it must change nothing in it,
// which is why it calls no function.
class Expression {
  public:
    // The value of a variable, or nullptr when none has that name.
    using Lookup = std::function<const Value*(const std::string&)>;

    explicit Expression(const std::string& text);
    // Throws when the text is not an expression, or has no value with the variables there are.
    Value value(const Lookup& lookup) const;

  private:
    std::shared_ptr<const Expr> expr_;
    std::string error_; // of the text, told by `value`: that is where the user is looking
};
