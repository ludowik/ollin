#include "file_module.h"
#include "module_utils.h"
#include "modules.h"
#include "paths.h"
#include "value.h"
#include "vm.h"
#include <filesystem>
#include <fstream>
#include <iterator>
#include <stdexcept>
#include <unordered_map>

// The `file` module: file.read(name) gives the bytes of a binary file as an array of integers 0..255 (the byte at
// offset 0 is element 1, like every array), and file.exists(name) says whether read would find it.
//
// The name is looked for where every other resource is: the bytes the host handed over under that name, then beside
// the program, then the name as written (asset_candidates, paths.h). There is no size limit: a file is as large as
// the memory the array can take, sixteen bytes of Value for each byte of the file.

namespace {

std::unordered_map<std::string, std::vector<uint8_t>>& preloaded() {
    static std::unordered_map<std::string, std::vector<uint8_t>> table;
    return table;
}

// The first place `name` is a regular file, beside the program or as written (asset_candidates), and the places looked at
// on the way: what `read` finds and what `exists` says are one question, asked here.
bool find_path(const std::string& name, std::string& found, std::vector<std::string>& tried) {
    for (const std::string& path : asset_candidates(name)) {
        tried.push_back(path);
        std::error_code ec;
        if (std::filesystem::is_regular_file(path, ec)) {
            found = path;
            return true;
        }
    }
    return false;
}

// The bytes of `name`, or false with the places that were looked at. An unreadable file is an error, not a miss:
// it is there, and saying "not found" would send the author looking in the wrong direction.
bool find_bytes(const std::string& name, std::vector<uint8_t>& out, std::vector<std::string>& tried) {
    auto it = preloaded().find(name);
    if (it != preloaded().end()) {
        out = it->second;
        return true;
    }
    std::string path;
    if (!find_path(name, path, tried)) {
        return false;
    }
    std::ifstream in(path, std::ios::binary);
    if (!in) {
        throw std::runtime_error("file.read: cannot open '" + path + "'");
    }
    out.assign(std::istreambuf_iterator<char>(in), std::istreambuf_iterator<char>());
    return true;
}

int file_read(CallCtx& ctx) {
    const std::string& name = str_arg(ctx.args, ctx.argc, 0, "file.read");
    std::vector<uint8_t> bytes;
    std::vector<std::string> tried;
    if (!find_bytes(name, bytes, tried)) {
        std::string where;
        for (const std::string& path : tried) {
            where += (where.empty() ? "" : ", ") + path;
        }
        throw std::runtime_error("file.read: '" + name + "' not found (looked in: " + where + ")");
    }
    Value array = Value::make_array();
    for (uint8_t b : bytes) {
        array.array_push(Value((int64_t)b));
    }
    return ctx.ret(array);
}

int file_exists(CallCtx& ctx) {
    const std::string& name = str_arg(ctx.args, ctx.argc, 0, "file.exists");
    std::string path;
    std::vector<std::string> tried;
    return ctx.ret(Value::make_bool(preloaded().count(name) > 0 || find_path(name, path, tried)));
}

} // namespace

void file_preload(const std::string& name, std::vector<uint8_t> bytes) {
    preloaded()[name] = std::move(bytes);
}

void file_preload_reset() {
    preloaded().clear();
}

Value make_file_module() {
    return MapBuilder().fn("read", file_read).fn("exists", file_exists).done();
}
