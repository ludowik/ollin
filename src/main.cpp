#include "compiler.h"
#include "disasm.h"
#include "lexer.h"
#include "modules/data_module.h"
#include "parser.h"
#include "paths.h"
#include "vm.h"
#ifdef OLLIN_DEBUGGER
#include "debugger.h"
#endif
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <memory>
#include <sstream>
#include <string>
#include <unordered_set>
#include <vector>

static void append_program(Program& dst, Program src) {
    for (auto& s : src.stmts)
        dst.stmts.push_back(std::move(s));
    // source_files entries from src are already in the shared table — no merge needed
}

#ifdef OLLIN_DEBUGGER
// The debug engine out of a browser: the commands come from the standard input, one a line, those before `run` first, and
// each message of the debugger is a line of the output. The end of the input lets the program go on by itself.
static void debug_from_stdin(Compiler& compiler, const Chunk& chunk, int entry_file) {
    Debugger& d = debugger();
    d.load(compiler.take_debug_info(), chunk, entry_file);
    d.wait = [&d](const std::string& message) {
        std::cout << message << std::endl;
        std::string line;
        if (std::getline(std::cin, line))
            return line;
        d.command("breakpoints {}");
        return std::string("continue");
    };
    std::string line;
    while (std::getline(std::cin, line) && line != "run")
        d.command(line);
}
#endif

int main(int argc, char* argv[]) {
    // `ollin --dump <script>` compiles the script and prints its bytecode instead of running it; `ollin --opcodes`
    // lists the opcodes the engine knows.
    if (argc == 2 && std::string(argv[1]) == "--opcodes") {
        std::cout << opcode_names();
        return 0;
    }
    bool dump = argc >= 2 && std::string(argv[1]) == "--dump";
    int script_arg = dump ? 2 : 1;
    std::string script_path = (argc <= script_arg) ? "main.ol" : argv[script_arg];
    std::string dir = path_dir(script_path);
    program_dir_set(dir);   // where the script's resources live, whatever the current directory

    // `data` persistence: a "<script>.data.json" sidecar for the project, plus a home file
    // for the global store.
    {
        const char* home = std::getenv("HOME");
        std::string global = (home ? std::string(home) + "/" : "") + ".ollin-data-global.json";
        data_set_native_paths(script_path + ".data.json", global);
    }

    try {
        auto imported = std::make_shared<std::unordered_set<std::string>>();
        auto source_files = std::make_shared<std::vector<std::string>>();
        Program program;

        // config.ol is optional — it takes file_idx 0 when present
        {
            std::string cfg_path = dir + "config.ol";
            std::ifstream f(cfg_path);
            if (f) {
                std::ostringstream ss;
                ss << f.rdbuf();
                int fi = (int)source_files->size();
                source_files->push_back(cfg_path);
                append_program(program, Parser(Lexer(ss.str(), cfg_path, fi).tokenize(),
                                             dir, imported, nullptr, source_files).parse());
            }
        }

        std::ifstream main_file(script_path);
        if (!main_file) {
            std::cerr << "cannot open: " << script_path << '\n';
            return 1;
        }
        std::ostringstream ss;
        ss << main_file.rdbuf();
        int fi = (int)source_files->size();
        source_files->push_back(script_path);
        append_program(program, Parser(Lexer(ss.str(), script_path, fi).tokenize(),
                                     dir, imported, nullptr, source_files).parse());
        // parse() snapshots *source_files into program.source_files, which the compiler then
        // copies into chunk.source_files.
        program.source_files = *source_files;

        Compiler compiler;
        Chunk chunk = compiler.compile(program);
        if (dump) {
            std::cout << disassemble(chunk, compiler.func_debug());
            return 0;
        }
        VM vm;
#ifdef OLLIN_DEBUGGER
        debug_from_stdin(compiler, chunk, fi);
#endif
        vm.execute(std::move(chunk));
        vm.run_entry_hooks(); // setup(), then draw() through gfx.run: logic shared by the native and WASM builds
    } catch (const std::exception& e) {
        std::cerr << e.what() << '\n'; // filename:line is already part of the message
        return 1;
    }
    return 0;
}
