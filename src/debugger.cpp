#include "debugger.h"
#include "modules/json_module.h"
#include "modules/modules.h"
#include "vm.h"
#include <algorithm>
#include <chrono>
#include <set>
#include <sstream>

Debugger& debugger() {
    static Debugger d;
    return d;
}

static constexpr double k_breath_seconds = 0.25;
static constexpr size_t k_page = 100;      // elements sent for one `expand`, and calls sent at a stop
static constexpr size_t k_text_max = 200;  // bytes of a string shown

static double now_seconds() {
    using namespace std::chrono;
    return duration<double>(steady_clock::now().time_since_epoch()).count();
}

static Value record(std::initializer_list<std::pair<const char*, Value>> fields) {
    Value m = Value::make_map();
    for (const auto& [name, v] : fields)
        m.map_set(Value(name), v);
    return m;
}

void Debugger::load(DebugInfo info, const Chunk& chunk, int entry_file) {
    entry_file_ = entry_file;
    info_ = std::move(info);
    files_ = chunk.source_files; // step_ stays: a pause may have been asked while the program was loaded
    program_names_ = {info_.program->begin(), info_.program->end()};
    for (auto& names : info_.outer) // what is left hides a variable of the program, or is none
        names.erase(std::remove_if(names.begin(), names.end(),
                                   [&](const auto& local) {
                                       const auto known = program_names_.find(local.first);
                                       return local.second >= 0 && known != program_names_.end() &&
                                              known->second == local.second;
                                   }),
                    names.end());
    global_names_.clear();
    for (size_t i = 0; i < chunk.identifiers.size(); ++i)
        global_names_[chunk.identifiers[i]] = i;
    program_regs_ = nullptr;
    program_captured_.clear();
    last_texts_.clear();
    last_places_.clear();
    refs_.clear();
    places_.clear();
    arm();
    breathed();
}

void Debugger::breathed() {
    last_breath_ = now_seconds();
}

// A line that holds no statement (blank, a comment, the header of a function) stops at the next one that does. A line
// written `if x then return end` holds several: only the first of each function stops, or one breakpoint would stop twice.
void Debugger::arm() {
    armed_.assign(info_.markers.size(), Armed{});
    for (size_t f = 0; f < files_.size(); ++f) {
        auto it = breakpoints_.find(files_[f]);
        if (it == breakpoints_.end())
            continue;
        std::set<int> lines;
        for (const auto& m : info_.markers)
            if (m.loc.file_idx == f)
                lines.insert(m.loc.line);
        std::map<int, Armed> wanted;
        for (const Breakpoint& b : it->second) {
            auto at = lines.lower_bound(b.line);
            if (at == lines.end())
                continue;
            Armed& armed = wanted[*at]; // several may come to one statement
            armed.on = true;
            armed.always = armed.always || !b.condition;
            if (b.condition)
                armed.conditions.push_back(b.condition);
        }
        std::set<std::pair<int, int>> seen;
        for (size_t i = 0; i < info_.markers.size(); ++i) {
            const auto& m = info_.markers[i];
            const auto at = m.loc.file_idx == f ? wanted.find(m.loc.line) : wanted.end();
            if (at != wanted.end() && seen.insert({m.func, m.loc.line}).second)
                armed_[i] = at->second;
        }
    }
}

void Debugger::command(const std::string& text) {
    size_t end = text.find('\n');
    if (end != std::string::npos) {
        command(text.substr(0, end));
        command(text.substr(end + 1));
        return;
    }
    std::istringstream in(text);
    std::string word;
    in >> word;
    auto list = [&in] {
        std::string json;
        std::getline(in, json);
        return json_decode(json, "debugger");
    };
    if (word == "pause") {
        step_ = Step::PAUSE;
    } else if (word == "entry") {
        step_ = Step::ENTRY;
    } else if (word == "breakpoints") {
        breakpoints_.clear();
        const Value files = list();
        if (files.is_map())
            files.mptr->for_each([&](const Value& file, const Value& lines) {
                for (int64_t i = 1; lines.is_array() && i <= lines.array_size(); ++i) {
                    const Value b = lines.array_get(i);
                    Breakpoint one{(int)(b.is_map() ? b.map_get(Value("line")) : b).as_int(), nullptr};
                    if (b.is_map())
                        one.condition = std::make_shared<Expression>(b.map_get(Value("condition")).as_string());
                    breakpoints_[file.as_string()].push_back(std::move(one));
                }
            });
        arm();
    } else if (word == "watch") {
        watched_.clear();
        const Value texts = list();
        for (int64_t i = 1; texts.is_array() && i <= texts.array_size(); ++i) {
            const std::string text = texts.array_get(i).as_string();
            watched_.push_back({text, Expression(text)});
        }
    }
}

bool Debugger::asked_to_pause() const {
    return step_ == Step::PAUSE || step_ == Step::ENTRY;
}

// Whether a breakpoint stops the program there. One whose condition cannot be told does, and says why in `trouble`:
// passing by in silence would look like a condition that never holds.
bool Debugger::reaches(const VM& vm, Wide index, std::string& trouble) const {
    if (!armed_[index].on)
        return false;
    if (armed_[index].always)
        return true;
    Place here;
    here.marker = (int)index;
    here.regs = vm.regs.data() + vm.call_stack.back().reg_base;
    here.closure = vm.call_stack.back().closure.get();
    for (const auto& condition : armed_[index].conditions) {
        try {
            if (!is_falsy(condition->value([&](const std::string& name) { return find(vm, here, name); })))
                return true;
        } catch (const std::runtime_error& e) {
            trouble = std::string("The condition of this breakpoint: ") + e.what();
            return true;
        }
    }
    return false;
}

bool Debugger::step_ends(Wide index, size_t depth) const {
    // Another line than the one left, or the same one reached again: a loop, or a new call.
    auto moved = [&] {
        const SourceLoc& a = info_.markers[index].loc;
        const SourceLoc& b = info_.markers[last_marker_].loc;
        return a.line != b.line || a.file_idx != b.file_idx || index <= last_marker_;
    };
    switch (step_) {
    case Step::NONE:
        return false;
    case Step::PAUSE:
        return true;
    case Step::ENTRY:
        return info_.markers[index].loc.file_idx == (size_t)entry_file_;
    case Step::INTO:
        return depth != step_depth_ || moved();
    case Step::OVER:
        return depth < step_depth_ || (depth == step_depth_ && moved());
    case Step::OUT:
        return depth < step_depth_;
    }
    return false;
}

void Debugger::at_marker(VM& vm, Wide index) {
    if (!program_regs_) // the first statement is the top level's, and its registers never move
        program_regs_ = vm.regs.data();
    if (breathe && ++since_check_ >= 1024) {
        since_check_ = 0;
        if (now_seconds() - last_breath_ > k_breath_seconds) {
            std::string text = breathe();
            breathed();
            if (!text.empty())
                command(text);
        }
    }
    if (step_ == Step::NONE && !armed_[index].on)
        return;
    // A coroutine has a call stack of its own, above everything its resumer has called.
    size_t depth = (size_t)vm.co_depth_ * 10000000 + vm.call_stack.size();
    std::string trouble;
    const bool reached = reaches(vm, index, trouble);
    if (!reached && !step_ends(index, depth))
        return;
    find_places(vm);
    Value message = state(vm, reached ? "breakpoint" : asked_to_pause() ? "pause" : "step");
    if (!trouble.empty())
        message.map_set(Value("message"), Value(trouble));
    converse(vm, message);
    step_depth_ = depth;
    last_marker_ = index;
}

bool Debugger::nothing_catches(const VM& vm) const {
    return vm.handler_stack.empty() && !vm.resumer_catches_ && !vm.call_stack.empty();
}

void Debugger::at_error(VM& vm, const std::string& message) {
    if (!nothing_catches(vm))
        return;
    find_places(vm);
    last_places_.clear(); // the statement did not end: it assigned nothing
    // That of the instruction, which is not the first line of a statement written on several.
    const size_t at = vm.ip > 0 ? vm.ip - 1 : 0;
    if (at < vm.ch->lines.size())
        places_[0].loc.line = vm.ch->lines[at].line;
    Value told = state(vm, "error");
    told.map_set(Value("message"), Value(message));
    converse(vm, told);
    step_ = Step::NONE;
}

// Sends a stop, and answers the host until it makes the program run.
void Debugger::converse(VM& vm, Value message) {
    if (stopped)
        stopped();
    size_t place = 0; // the call whose variables are shown
    for (;;) {
        std::string text = wait(json_encode(message, "debugger"));
        std::istringstream in(text);
        std::string word;
        size_t number = 0, from = 0;
        in >> word >> number >> from;
        if (word == "frame") {
            refs_.clear();
            place = number;
            message = record({{"scopes", scopes(visible(vm, place))}, {"watched", watched(vm, place)}});
        } else if (word == "watch") {
            command(text);
            message = record({{"watched", watched(vm, place)}});
        } else if (word == "expand") {
            message = expand(number, from);
        } else if (word == "breakpoints") {
            command(text);
            message = Value::make_map();
        } else {
            step_ = word == "into" ? Step::INTO : word == "over" ? Step::OVER : word == "out" ? Step::OUT : Step::NONE;
            break;
        }
    }
    last_places_ = std::move(places_);
    places_.clear();
    refs_.clear();
    breathed();
}

void Debugger::top_level_ends(VM& vm) {
    program_regs_ = vm.regs.data();
    const auto& frame = vm.call_stack.back();
    if (!frame.open_upvals)
        return;
    for (Upvalue* uv : *frame.open_upvals) {
        ++uv->refcount;
        program_captured_[uv->reg_idx].reset(uv);
    }
}

int Debugger::function_at(CodeAddr pc) const {
    int found = -1;
    for (size_t i = 0; i < info_.funcs.size(); ++i)
        if (info_.funcs[i].start <= pc && pc < info_.funcs[i].end &&
            (found < 0 || info_.funcs[i].start > info_.funcs[found].start))
            found = (int)i;
    return found;
}

// The statement that holds the instruction `pc`: the last marker before it in the same function, whose own code surrounds
// the functions declared inside it.
int Debugger::marker_before(CodeAddr pc, int func) const {
    auto it = std::upper_bound(info_.markers.begin(), info_.markers.end(), pc,
                               [](CodeAddr at, const DebugInfo::Marker& m) { return at < m.pc; });
    while (it != info_.markers.begin()) {
        --it;
        if (it->func == func)
            return (int)(it - info_.markers.begin());
    }
    return -1;
}

void Debugger::find_places(VM& vm) {
    places_.clear();
    CodeAddr pc = vm.ip - 1; // ip is past the instruction that runs, a marker here and a call in the frames below
    for (size_t i = vm.call_stack.size(); i-- > 0;) {
        const auto& frame = vm.call_stack[i];
        Place p;
        int func = function_at(pc);
        p.marker = marker_before(pc, func);
        if (p.marker >= 0)
            p.loc = info_.markers[p.marker].loc;
        p.name = func < 0 ? "program" : info_.funcs[func].name;
        p.regs = vm.regs.data() + frame.reg_base;
        p.closure = frame.closure.get();
        places_.push_back(p);
        if (frame.return_ip == 0 || places_.size() == k_page)
            break;
        pc = frame.return_ip - 1;
    }
}

static std::string clipped(std::string s) {
    if (s.size() <= k_text_max)
        return s;
    size_t n = k_text_max;
    while (n > 0 && ((unsigned char)s[n] & 0xC0) == 0x80) // never inside a UTF-8 character
        --n;
    return s.substr(0, n) + "…";
}

static size_t element_count(const Value& v) {
    return v.is_array() ? (size_t)v.array_size() : v.is_map() || v.is_class() ? v.mptr->size() : 0;
}

// Never through __str: showing a value must not run the program. The type is told apart, beside the name.
static std::string text_of(const Value& v) {
    if (v.is_string())
        return json_encode(Value(clipped(v.as_string())), "debugger");
    if (v.is_map() && !v.class_of().is_nil())
        return v.class_of().class_name();
    if (v.is_array() || v.is_map())
        return "of " + std::to_string(element_count(v));
    return value_to_string_plain(v);
}

std::string element_path(const Value& key) {
    return key.is_string() ? "." + key.as_string() : "[" + value_to_string_plain(key) + "]";
}

// f(key, value) for `count` elements at most, after the `from` first ones.
template <typename F>
static void for_each_element(const Value& v, size_t from, size_t count, F f) {
    const size_t end = std::min(element_count(v), from + count);
    if (v.is_array()) {
        for (size_t i = from; i < end; ++i)
            f(Value((int64_t)i + 1), v.array_get((int64_t)i + 1));
    } else if (end > from) {
        size_t i = 0;
        v.mptr->for_each([&](const Value& key, const Value& e) {
            if (i >= from && i < end)
                f(key, e);
            ++i;
        });
    }
}

Value Debugger::variable(const std::string& name, const Value& v) {
    Value out = record({{"name", Value(name)}, {"text", Value(text_of(v))}, {"type", Value(v.type_name())}});
    if (element_count(v) > 0) {
        out.map_set(Value("ref"), Value((int64_t)refs_.size()));
        refs_.push_back(v);
    }
    return out;
}

Value Debugger::expand(size_t ref, size_t from) {
    Value items = Value::make_array();
    size_t total = 0;
    if (ref < refs_.size()) {
        const Value held = refs_[ref]; // `variable` appends to refs_
        total = element_count(held);
        for_each_element(held, from, k_page, [&](const Value& key, const Value& e) {
            items.array_push(variable(key.is_string() ? key.as_string() : element_path(key), e));
        });
    }
    return record({{"variables", items}, {"total", Value((int64_t)total)}});
}

static const Value& upvalue_value(const Upvalue& uv) {
    return uv.closed ? uv.val : uv.file[uv.frame_base + uv.reg_idx];
}

// A function, a class or a module is what the program is made of, not what it is doing.
static bool is_state(const Value& v) {
    return !v.is_callable() && !(v.is_map() && v.mptr->kind != Map::PLAIN);
}

const Value& Debugger::program_variable(int reg) const {
    auto it = program_captured_.find(reg);
    return it != program_captured_.end() ? upvalue_value(*it->second) : program_regs_[reg];
}

// The variable a name means at `place`, whatever it holds: a class or an enum too, which `visible` leaves out.
const Value* Debugger::find(const VM& vm, const Place& place, const std::string& name) const {
    const auto& marker = info_.markers[place.marker];
    for (const auto& [known, reg] : *marker.locals)
        if (known == name)
            return &place.regs[reg];
    if (marker.func >= 0) {
        if (place.closure)
            for (const auto& [known, index] : info_.captured[marker.func])
                if (known == name && index < (int)place.closure->upvals.size())
                    return &upvalue_value(*place.closure->upvals[index]);
        for (const auto& local : info_.outer[marker.func])
            if (local.first == name)
                throw std::runtime_error("'" + name + "' is of the function around this one, which does not use it");
        const auto known = program_names_.find(name);
        if (known != program_names_.end())
            return &program_variable(known->second);
    }
    const auto global = global_names_.find(name);
    if (global != global_names_.end() && vm.globals_init[global->second])
        return &vm.globals[global->second];
    return nullptr;
}

std::vector<Debugger::Scope> Debugger::visible(const VM& vm, size_t place) const {
    using Variables = decltype(Scope::variables);
    std::vector<Scope> groups;
    auto group = [&](const char* title, bool own, Variables vars) {
        std::sort(vars.begin(), vars.end(), [](const auto& a, const auto& b) { return a.first < b.first; });
        if (!vars.empty())
            groups.push_back({title, own, std::move(vars)});
    };

    bool top_level = false;
    if (place < places_.size() && places_[place].marker >= 0) {
        const Place& p = places_[place];
        const auto& marker = info_.markers[p.marker];
        top_level = marker.func < 0;
        Variables vars;
        std::set<std::string> seen;
        for (const auto& [name, reg] : *marker.locals) {
            seen.insert(name);
            if (!top_level || is_state(p.regs[reg]))
                vars.push_back({name, &p.regs[reg]});
        }
        if (p.closure && marker.func >= 0)
            for (const auto& [name, index] : info_.captured[marker.func])
                if (index < (int)p.closure->upvals.size() && !seen.count(name))
                    vars.push_back({name, &upvalue_value(*p.closure->upvals[index])});
        group(top_level ? "Program" : "Function", true, std::move(vars));
    }
    Variables vars;
    if (!top_level)
        for (const auto& [name, reg] : *info_.program) {
            const Value& v = program_variable(reg);
            if (is_state(v))
                vars.push_back({name, &v});
        }
    group("Program", false, std::move(vars));

    static const std::set<std::string> engine = [] {
        std::set<std::string> names(builtin_module_names().begin(), builtin_module_names().end());
        names.insert(builtin_func_names().begin(), builtin_func_names().end());
        return names;
    }();
    vars.clear();
    for (size_t i = 0; i < vm.globals.size() && i < vm.ch->identifiers.size(); ++i) {
        const std::string& name = vm.ch->identifiers[i];
        if (vm.globals_init[i] && !engine.count(name) && is_state(vm.globals[i]))
            vars.push_back({name, &vm.globals[i]});
    }
    group("Globals", false, std::move(vars));
    return groups;
}

Value Debugger::scopes(const std::vector<Scope>& visible) {
    Value out = Value::make_array();
    for (const Scope& scope : visible) {
        Value items = Value::make_array();
        for (const auto& [name, v] : scope.variables)
            items.array_push(variable(name, *v));
        out.array_push(
            record({{"title", Value(scope.title)}, {"own", Value::make_bool(scope.own)}, {"variables", items}}));
    }
    return out;
}

// What the statement that has just ended assigned: the one its call was at when the program last stopped, there or in a
// function it called.
std::set<std::string> Debugger::just_written() const {
    if (places_.empty() || places_[0].marker < 0)
        return {};
    const Place& here = places_[0];
    for (const Place& p : last_places_)
        if (p.marker >= 0 && p.regs == here.regs && info_.markers[p.marker].func == info_.markers[here.marker].func) {
            const auto& writes = info_.markers[p.marker].writes;
            return {writes.begin(), writes.end()};
        }
    return {};
}

// The expressions watched, as variables; one that has no value in the call shown has an `error` instead.
Value Debugger::watched(const VM& vm, size_t place) {
    Value out = Value::make_array();
    for (const auto& [text, expression] : watched_) {
        try {
            out.array_push(variable(text, expression.value([&](const std::string& name) -> const Value* {
                const bool known = place < places_.size() && places_[place].marker >= 0;
                return known ? find(vm, places_[place], name) : nullptr;
            })));
        } catch (const std::runtime_error& e) {
            out.array_push(record({{"name", Value(text)}, {"error", Value(e.what())}}));
        }
    }
    return out;
}

// What differs from the last stop, in the variables and one level under them, and what was just assigned, were it the
// value it had; `last_texts_` is brought up to date.
Value Debugger::changes(const std::vector<Scope>& visible) {
    Value out = Value::make_array();
    std::map<std::string, std::map<std::string, std::string>> texts;
    std::set<std::string> written = just_written();
    std::set<const Value*> shown; // a captured variable is both the function's and the program's
    std::set<const void*> seen; // an object is reached by several names (self): its fields are told once
    for (const auto& [title, own, vars] : visible) {
        // The variables of a call are compared with those of the same call only.
        const std::string scope =
            own && info_.markers[places_[0].marker].func >= 0
                ? std::to_string(places_[0].regs - program_regs_) + " " + places_[0].name
                : title;
        const auto last = last_texts_.find(scope);
        auto& now = texts[scope];
        auto note = [&](const std::string& variable_name, const std::string& path, const Value& v, bool told) {
            const std::string& text = now[path] = text_of(v);
            bool changed = written.erase(path) > 0; // the innermost variable of that name is the one assigned
            if (!changed && told && last != last_texts_.end()) {
                const auto was = last->second.find(path);
                changed = was == last->second.end() ? !v.is_nil() : was->second != text;
            }
            // An element is a copy, which has no address of its own; `seen` answers for it.
            if (changed && (path != variable_name || shown.insert(&v).second))
                out.array_push(variable(path, v));
        };
        for (const auto& [name, v] : vars) {
            note(name, name, *v, true);
            const size_t size = element_count(*v);
            // One that was too large to be noted has no last texts, which would make all of it new.
            const bool known = last != last_texts_.end() && last->second.count(name + ".");
            if (size > k_page || !(v->is_array() || v->is_map()))
                continue;
            now[name + "."] = "";
            const void* id = v->is_array() ? (const void*)v->aptr : (const void*)v->mptr;
            const bool told = known && seen.insert(id).second;
            for_each_element(*v, 0, size, [&, &name = name](const Value& key, const Value& e) {
                note(name, name + element_path(key), e, told);
            });
        }
    }
    last_texts_ = std::move(texts);
    return out;
}

Value Debugger::state(const VM& vm, const char* reason) {
    Value frames = Value::make_array();
    for (const Place& p : places_) {
        std::string file = p.loc.file_idx < files_.size() ? files_[p.loc.file_idx] : "";
        frames.array_push(record({{"name", Value(p.name)}, {"file", Value(file)}, {"line", Value((int64_t)p.loc.line)}}));
    }
    refs_.clear();
    const auto shown = visible(vm, 0);
    Value changed = changes(shown);
    if (step_ == Step::NONE || asked_to_pause()) // after a run up to a breakpoint, all that moves would be there
        changed = Value::make_array();
    return record({{"reason", Value(reason)},
                   {"frames", frames},
                   {"changed", changed},
                   {"scopes", scopes(shown)},
                   {"watched", watched(vm, 0)}});
}
