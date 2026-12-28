#pragma once
#include "value.h"
#include <functional>
#include <memory>
#include <string>

struct Expr;

// The condition of a breakpoint. It is computed here rather than compiled into the program: it may change while the
// program is stopped, and it must change nothing in it, which is why it calls no function.
class Condition {
  public:
    // The value of a variable, or nullptr when none has that name.
    using Lookup = std::function<const Value*(const std::string&)>;

    explicit Condition(const std::string& text);
    // Throws when the text is not a condition, or cannot be told with the values there are.
    bool holds(const Lookup& lookup) const;

  private:
    std::shared_ptr<const Expr> expr_;
    std::string error_; // of the text, told by `holds`: the program stops there, where the user is looking
};
