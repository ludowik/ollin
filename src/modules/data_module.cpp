#include "data_module.h"
#include "json_module.h"
#include "value.h"
#include "vm.h"
#include <cstdio>
#include <map>
#include <stdexcept>
#include <string>
#ifdef __EMSCRIPTEN__
#include <emscripten/val.h>
#endif

// Two scopes: PROJECT, isolated per project, and GLOBAL, shared across projects. Values live in
// memory during the run, encoded and typed, and every write is persisted immediately
// (write-through): one key at a time on the web, the whole scope in its file natively.

enum Scope { S_PROJECT = 0, S_GLOBAL = 1 };

static std::map<std::string, std::string> s_store[2];   // [scope]: key to encoded value
#ifndef __EMSCRIPTEN__
static std::string s_file[2];                            // native: one sidecar file per scope
#endif

// Typed encoding of a Value to and from the stored string.
// 'i'<integer>, 'f'<double>, 's'<raw>, 'b'<0|1>, 'j'<JSON text> for an array or a map (nested as deep as JSON allows).
// The JSON writes a map with its keys sorted, so the same value always gives the same text, which is what lets a write
// of an unchanged value be skipped (data_set). A map comes back a plain map: a class instance is kept as its fields.
// The 'b' prefix came with the boolean becoming a type of its own: `true` no longer being the
// integer 1, it fell into the throw and data.set("flag", true) failed on a message that promised
// booleans. A value written EARLIER as 'i1' reads back as an integer — which is what it was, and
// scripts test it for truth (if v), so nothing breaks.
static std::string encode_value(const Value& v) {
    if (v.is_bool())
        return std::string("b") + (v.as_bool() ? "1" : "0");
    if (v.is_integer())
        return std::string("i") + std::to_string(v.as_int());
    if (v.is_float()) {
        char buf[32];
        snprintf(buf, sizeof(buf), "f%.17g", v.as_float());
        return buf;
    }
    if (v.is_string())
        return std::string("s") + v.as_string();
    if (v.is_array() || v.tag == Value::T_MAP)
        return std::string("j") + json_encode(v, "data.set");
    throw std::runtime_error("data: value must be a number, string, boolean, array or map");
}
static Value decode_value(const std::string& enc) {
    if (enc.empty())
        return Value();
    std::string rest = enc.substr(1);
    if (enc[0] == 'i')
        return Value((int64_t)std::stoll(rest));
    if (enc[0] == 'f')
        return Value(std::stod(rest));
    if (enc[0] == 'b')
        return Value::make_bool(rest == "1");
    if (enc[0] == 'j') {
        try {
            return json_decode(rest, "data.get");
        } catch (const std::runtime_error&) {
            return Value();   // a stored text that is no longer valid reads as a missing key, as a damaged file does
        }
    }
    return Value(rest);   // 's': a raw string
}

#ifndef __EMSCRIPTEN__
// Serializing a scope to and from a flat JSON object {key: value}.
static void json_escape(const std::string& s, std::string& out) {
    out += '"';
    for (char c : s) {
        switch (c) {
            case '"':  out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if ((unsigned char)c < 0x20) {
                    char b[8];
                    snprintf(b, sizeof(b), "\\u%04x", (unsigned char)c);
                    out += b;
                } else {
                    out += c;   // a multi-byte UTF-8 sequence passes through as it is
                }
        }
    }
    out += '"';
}
static std::string serialize(int scope) {
    std::string out = "{";
    bool first = true;
    for (auto& kv : s_store[scope]) {
        if (!first)
            out += ",";
        first = false;
        json_escape(kv.first, out);
        out += ":";
        json_escape(kv.second, out);
    }
    out += "}";
    return out;
}
static bool parse_json_string(const std::string& s, size_t& i, std::string& out) {
    if (i >= s.size() || s[i] != '"')
        return false;
    i++;
    out.clear();
    while (i < s.size()) {
        char c = s[i++];
        if (c == '"')
            return true;
        if (c != '\\') {
            out += c;
            continue;
        }
        if (i >= s.size())
            return false;
        char e = s[i++];
        switch (e) {
            case 'n': out += '\n'; break;
            case 'r': out += '\r'; break;
            case 't': out += '\t'; break;
            case 'u': {
                if (i + 4 > s.size())
                    return false;
                out += (char)std::stoi(s.substr(i, 4), nullptr, 16);   // we only emit \u below 0x20, which is one byte
                i += 4;
                break;
            }
            default: out += e; break;   // \" \\ \/ …
        }
    }
    return false;
}
static void deserialize(int scope, const std::string& blob) {
    s_store[scope].clear();
    size_t i = 0;
    auto skip_ws = [&]() {
        while (i < blob.size() && (blob[i] == ' ' || blob[i] == '\n' || blob[i] == '\r' || blob[i] == '\t'))
            i++;
    };
    skip_ws();
    if (i >= blob.size() || blob[i] != '{')
        return;
    i++;
    skip_ws();
    if (i < blob.size() && blob[i] == '}')
        return;
    while (i < blob.size()) {
        skip_ws();
        std::string k, v;
        if (!parse_json_string(blob, i, k))
            return;
        skip_ws();
        if (i >= blob.size() || blob[i] != ':')
            return;
        i++;
        skip_ws();
        if (!parse_json_string(blob, i, v))
            return;
        s_store[scope][k] = v;
        skip_ws();
        if (i < blob.size() && blob[i] == ',') {
            i++;
            continue;
        }
        break;
    }
}

static void persist(int scope) {
    if (s_file[scope].empty())
        return;
    std::string blob = serialize(scope);
    FILE* f = fopen(s_file[scope].c_str(), "wb");
    if (f) {
        fwrite(blob.data(), 1, blob.size(), f);
        fclose(f);
    }
}
static void persist_key(int scope, const std::string&) {
    persist(scope);
}
static void persist_clear(int scope) {
    persist(scope);
}
#else
static void persist_key(int scope, const std::string& key) {
    auto host = emscripten::val::global("window")["__ollinData"];
    if (host.isUndefined())
        return;
    auto it = s_store[scope].find(key);
    if (it == s_store[scope].end())
        host.call<void>("remove", scope, key);
    else
        host.call<void>("save", scope, key, it->second);
}
static void persist_clear(int scope) {
    auto host = emscripten::val::global("window")["__ollinData"];
    if (!host.isUndefined())
        host.call<void>("clear", scope);
}
#endif

// Shared implementations, parameterized by scope.
static Value data_get(int scope, Value* args, int argc) {
    if (argc < 1 || !args[0].is_string())
        throw std::runtime_error("data.get: expected a string key");
    auto it = s_store[scope].find(args[0].as_string());
    if (it == s_store[scope].end())
        return argc > 1 ? args[1] : Value();
    return decode_value(it->second);
}
static Value data_set(int scope, Value* args, int argc) {
    if (argc < 2 || !args[0].is_string())
        throw std::runtime_error("data.set: expected a string key and a value");
    const std::string& k = args[0].as_string();
    auto it = s_store[scope].find(k);
    if (args[1].is_nil()) {
        if (it == s_store[scope].end())
            return Value();
        s_store[scope].erase(it);
    } else {
        std::string enc = encode_value(args[1]);
        if (it != s_store[scope].end() && it->second == enc)
            return Value();   // nothing changed: it is not written again (a game saves twice a second)
        if (it != s_store[scope].end())
            it->second = enc;
        else
            s_store[scope].emplace(k, enc);
    }
    persist_key(scope, k);
    return Value();
}
static Value data_has(int scope, Value* args, int argc) {
    if (argc < 1 || !args[0].is_string())
        throw std::runtime_error("data.has: expected a string key");
    return Value::make_bool(s_store[scope].count(args[0].as_string()) != 0);
}
static Value data_delete(int scope, Value* args, int argc) {
    if (argc < 1 || !args[0].is_string())
        throw std::runtime_error("data.delete: expected a string key");
    const std::string& k = args[0].as_string();
    if (s_store[scope].erase(k) != 0)
        persist_key(scope, k);
    return Value();
}
static Value data_keys(int scope, Value* args, int argc) {
    (void)args; (void)argc;
    Value arr = Value::make_array();
    for (auto& kv : s_store[scope])
        arr.array_push(Value(kv.first));
    return arr;
}
static Value data_clear(int scope, Value* args, int argc) {
    (void)args; (void)argc;
    s_store[scope].clear();
    persist_clear(scope);
    return Value();
}

#ifdef __EMSCRIPTEN__
void data_reset() {
    s_store[S_PROJECT].clear();
    s_store[S_GLOBAL].clear();
}
void data_put(int scope, const std::string& key, const std::string& encoded) {
    s_store[scope == S_GLOBAL ? S_GLOBAL : S_PROJECT][key] = encoded;
}
#else
static std::string read_file(const std::string& path) {
    FILE* f = fopen(path.c_str(), "rb");
    if (!f)
        return "";
    std::string s;
    char buf[4096];
    size_t n;
    while ((n = fread(buf, 1, sizeof(buf), f)) > 0)
        s.append(buf, n);
    fclose(f);
    return s;
}
void data_set_native_paths(const std::string& project_file, const std::string& global_file) {
    s_file[S_PROJECT] = project_file;
    s_file[S_GLOBAL] = global_file;
    deserialize(S_PROJECT, read_file(project_file));
    deserialize(S_GLOBAL, read_file(global_file));
}
#endif

// Fills a map with a scope's six operations. The lambdas capture nothing, so they decay to
// function pointers, and the scope is fixed by having one dedicated function per scope.
static void fill_scope(Value& m, int scope) {
    if (scope == S_PROJECT) {
        m.map_set(Value(std::string("get")), Value::make_builtin([](CallCtx& ctx) { return ctx.ret(data_get(S_PROJECT, ctx.args, ctx.argc)); }));
        m.map_set(Value(std::string("set")), Value::make_builtin([](CallCtx& ctx) { return ctx.ret(data_set(S_PROJECT, ctx.args, ctx.argc)); }));
        m.map_set(Value(std::string("has")), Value::make_builtin([](CallCtx& ctx) { return ctx.ret(data_has(S_PROJECT, ctx.args, ctx.argc)); }));
        m.map_set(Value(std::string("delete")), Value::make_builtin([](CallCtx& ctx) { return ctx.ret(data_delete(S_PROJECT, ctx.args, ctx.argc)); }));
        m.map_set(Value(std::string("keys")), Value::make_builtin([](CallCtx& ctx) { return ctx.ret(data_keys(S_PROJECT, ctx.args, ctx.argc)); }));
        m.map_set(Value(std::string("clear")), Value::make_builtin([](CallCtx& ctx) { return ctx.ret(data_clear(S_PROJECT, ctx.args, ctx.argc)); }));
    } else {
        m.map_set(Value(std::string("get")), Value::make_builtin([](CallCtx& ctx) { return ctx.ret(data_get(S_GLOBAL, ctx.args, ctx.argc)); }));
        m.map_set(Value(std::string("set")), Value::make_builtin([](CallCtx& ctx) { return ctx.ret(data_set(S_GLOBAL, ctx.args, ctx.argc)); }));
        m.map_set(Value(std::string("has")), Value::make_builtin([](CallCtx& ctx) { return ctx.ret(data_has(S_GLOBAL, ctx.args, ctx.argc)); }));
        m.map_set(Value(std::string("delete")), Value::make_builtin([](CallCtx& ctx) { return ctx.ret(data_delete(S_GLOBAL, ctx.args, ctx.argc)); }));
        m.map_set(Value(std::string("keys")), Value::make_builtin([](CallCtx& ctx) { return ctx.ret(data_keys(S_GLOBAL, ctx.args, ctx.argc)); }));
        m.map_set(Value(std::string("clear")), Value::make_builtin([](CallCtx& ctx) { return ctx.ret(data_clear(S_GLOBAL, ctx.args, ctx.argc)); }));
    }
}

Value make_data_module() {
    Value m = Value::make_map();
    fill_scope(m, S_PROJECT);
    Value g = Value::make_map();
    fill_scope(g, S_GLOBAL);
    m.map_set(Value(std::string("shared")), g);   // "global" is an Ollin keyword, hence "shared"
    return m;
}
