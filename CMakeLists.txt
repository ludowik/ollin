cmake_minimum_required(VERSION 3.16)
project(ollin VERSION 0.1 LANGUAGES CXX)

set(CMAKE_SUPPRESS_DEVELOPER_WARNINGS 1 CACHE INTERNAL "")

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

if(MSVC)
    message(FATAL_ERROR "MSVC is not supported: the VM uses computed-goto (GNU extension), which requires GCC or Clang.")
endif()

set(BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(BUILD_GAMES    OFF CACHE BOOL "" FORCE)

# Native build WITH raylib, hence with a window and graphics, instead of the stub. OFF by
# default: the standard native build stays headless-safe, which the remote environments need,
# having no network access to raylib. Turn it on locally with -DOLLIN_NATIVE_RAYLIB=ON (a CMake
# cache local to build/, not shared) or through tools/native-gfx.sh (build-gfx/, the Xvfb tests).
option(OLLIN_NATIVE_RAYLIB "Native build with raylib graphics (default: stub)" OFF)

# Native build for a device whose graphics are OpenGL ES 3 rather than desktop OpenGL (the Linux systems of the
# retro handhelds: Mesa's Panfrost on a Mali GPU). It needs OLLIN_NATIVE_RAYLIB: raylib is then built on its SDL
# platform with an ES 3.0 context, and the 3D shaders take their "300 es" header, as under WebGL2.
option(OLLIN_GLES "Native raylib build on an OpenGL ES 3 context (SDL platform)" OFF)
if(OLLIN_GLES)
    set(PLATFORM "SDL" CACHE STRING "" FORCE)
    set(OPENGL_VERSION "ES 3.0" CACHE STRING "" FORCE)
endif()

# How the compiler holds its scoped name tables (see src/scope_tables.h). ON = one small map per
# scope, chained; OFF = a single map copied whole on entering a scope. The two produce the same
# bytecode; only the cost of compiling differs, and the switch exists so the two can be compared.
option(OLLIN_SCOPED_TABLES "Compiler scopes: chained tables (OFF = flat, copied per scope)" ON)
if(OLLIN_SCOPED_TABLES)
    add_compile_definitions(OLLIN_SCOPED_TABLES=1)
else()
    add_compile_definitions(OLLIN_SCOPED_TABLES=0)
endif()

# The 3D shaders live in src/shaders/*.glsl and are EMBEDDED in the binary: the file is read HERE,
# at configure time, and pasted into a generated header as a raw string. Nothing is read from disk
# when a program runs, exactly as for the engine fonts, so every target renders the same.
# CMAKE_CONFIGURE_DEPENDS re-runs the configuration when a .glsl changes, so editing a shader and
# rebuilding is enough — no explicit cmake call.
# One variable per shader, named after its file (lit.vert -> OLLIN_LIT_VERT), read by shader_sources.h.in.
foreach(shader lit.vert lit.frag fxaa.frag sdf.frag)
    string(TOUPPER "${shader}" shader_var)
    string(REPLACE "." "_" shader_var "${shader_var}")
    file(READ "${CMAKE_CURRENT_SOURCE_DIR}/src/shaders/${shader}" OLLIN_${shader_var})
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
                 "${CMAKE_CURRENT_SOURCE_DIR}/src/shaders/${shader}")
endforeach()
configure_file("${CMAKE_CURRENT_SOURCE_DIR}/src/modules/shader_sources.h.in"
               "${CMAKE_BINARY_DIR}/generated/shader_sources.h" @ONLY)
include_directories("${CMAKE_BINARY_DIR}/generated")

set(OLLIN_SOURCES
    src/chunk.cpp
    src/collections/array.cpp
    src/collections/map.cpp
    src/lexer.cpp
    src/parser.cpp
    src/compiler.cpp
    src/vm.cpp
    src/coroutine.cpp
    src/call_trace.cpp
    src/paths.cpp
    src/source_registry.cpp
    src/modules/modules.cpp
    src/modules/core_module.cpp
    src/modules/color_module.cpp
    src/modules/math_module.cpp
    src/modules/random_module.cpp
    src/modules/coroutine_module.cpp
    src/modules/string_module.cpp
    src/modules/array_module.cpp
    src/modules/map_module.cpp
    src/modules/data_module.cpp
    src/modules/date_module.cpp
    src/modules/tween_module.cpp
    src/modules/sound_module.cpp
    src/modules/sound_stream.cpp
    src/modules/sound_stream_api.cpp
    src/modules/json_module.cpp
    src/modules/file_module.cpp
    src/modules/https_module.cpp
)

if(EMSCRIPTEN)
    set(PLATFORM "Web"                     CACHE STRING "" FORCE)
    set(GRAPHICS "GRAPHICS_API_OPENGL_ES3" CACHE STRING "" FORCE)

    if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/libs/raylib/CMakeLists.txt")
        add_subdirectory(libs/raylib)
    else()
        include(FetchContent)
        FetchContent_Declare(raylib
            GIT_REPOSITORY https://github.com/raysan5/raylib.git
            GIT_TAG        6.0
            GIT_SHALLOW    TRUE
        )
        FetchContent_MakeAvailable(raylib)
    endif()

    # raylib disables JPG by default (config.h: SUPPORT_FILEFORMAT_JPG 0).
    # It is turned on so that image.load accepts .jpg/.jpeg, without touching the raylib
    # source: the value 1 wins over the #ifndef of config.h, which
    # avoids the #define STBI_NO_JPEG of rtextures.c.
    if(TARGET raylib)
        target_compile_definitions(raylib PRIVATE SUPPORT_FILEFORMAT_JPG=1)
    endif()

    function(add_web_engine target output)
        add_executable(${target} src/wasm_main.cpp ${OLLIN_SOURCES} ${ARGN} src/modules/graphics_module.cpp src/modules/graphics_context.cpp src/modules/graphics_style.cpp src/modules/graphics_shapes.cpp src/modules/graphics3d.cpp src/modules/graphics_camera.cpp src/modules/graphics_light.cpp src/modules/graphics_models.cpp src/modules/graphics_chunks.cpp src/modules/graphics_quat.cpp src/modules/keyboard_module.cpp src/modules/mouse_module.cpp src/modules/window_module.cpp src/modules/image_module.cpp src/modules/ui_module.cpp src/modules/engine_font.cpp src/modules/webcam_module.cpp src/modules/audio_module.cpp src/modules/sound_output.cpp src/modules/touch_module.cpp src/modules/motion_module.cpp src/modules/https_engine_web.cpp)
        target_include_directories(${target} PRIVATE src libs)
        target_compile_options(${target} PRIVATE -Wall -Wextra -fexceptions)
        set_target_properties(${target} PROPERTIES OUTPUT_NAME "${output}" SUFFIX ".js")
        target_link_libraries(${target} PRIVATE raylib)
        target_link_options(${target} PRIVATE
            -sMODULARIZE=1
            -sEXPORT_NAME=OllinModule
            # FIXED memory, with no growth — MANDATORY for iOS and WebKit. Since emsdk
            # 6.0.x, with ALLOW_MEMORY_GROWTH the WASM memory is a resizable ArrayBuffer
            # when the browser supports it. WebKit, however, REFUSES a
            # typed view over a resizable ArrayBuffer as an argument to
            # glTexImage2D, hence "srcData must be an instance of ArrayBufferView" on EVERY
            # texture upload: every graphics script crashes on iOS, while Chrome tolerates it, hence
            # an iOS-only bug. Fixed memory guarantees an ordinary ArrayBuffer, whose views
            # are accepted. 128 MB is roomy for the playground: the interpreter plus
            # raylib, about 40 MB, plus the user's data.
            -sALLOW_MEMORY_GROWTH=0
            -sINITIAL_MEMORY=134217728
            -sNO_EXIT_RUNTIME=1
            # The C stack of the program: emscripten's default is 64 KB, which a chain of coroutines each resuming the next overran
            # at about 30 levels (the tab crashed, with no message) — each level is a run_goto and a resume on this stack. A megabyte
            # holds the 100 levels the engine allows (k_max_co_depth in vm.h: raise one and the other) with room to spare, and counts inside
            # INITIAL_MEMORY.
            -sSTACK_SIZE=1048576
            -sDISABLE_EXCEPTION_CATCHING=0
            -sUSE_GLFW=3
            -sMAX_WEBGL_VERSION=2
            -sMIN_WEBGL_VERSION=2
            --bind
        )
        if(CMAKE_BUILD_TYPE STREQUAL "Debug")
            target_link_options(${target} PRIVATE -sASSERTIONS=1)
        endif()
    endfunction()
    add_web_engine(ollin_wasm ollin)
    # The debug engine (src/debugger.h), which a page loads in place of the other. Asyncify is what lets the program stop in
    # the middle of C++ while the browser goes on: it costs size and speed, hence a build of its own. Its stack holds every
    # C++ frame of the stopped program (4 KB by default, which one run_goto fills).
    add_web_engine(ollin_wasm_debug ollin-debug src/debugger.cpp src/debug_expression.cpp)
    target_compile_definitions(ollin_wasm_debug PRIVATE OLLIN_DEBUGGER)
    target_link_options(ollin_wasm_debug PRIVATE -sASYNCIFY=1 -sASYNCIFY_STACK_SIZE=1048576)
    # The date stamp is optional: a missing script does not break the build.
    if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/tools/update_build_date.py")
        add_custom_command(TARGET ollin_wasm POST_BUILD
            COMMAND python3 ${CMAKE_CURRENT_SOURCE_DIR}/tools/update_build_date.py
            COMMENT "Updating build date in docs/index.html"
        )
    endif()
else()
    if(OLLIN_NATIVE_RAYLIB)
        # raylib comes from libs/raylib when it exists, otherwise from FetchContent, which reuses
        # the cache when -DFETCHCONTENT_SOURCE_DIR_RAYLIB=<src> is passed; see native-gfx.sh.
        if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/libs/raylib/CMakeLists.txt")
            add_subdirectory(libs/raylib)
        else()
            include(FetchContent)
            FetchContent_Declare(raylib
                GIT_REPOSITORY https://github.com/raysan5/raylib.git
                GIT_TAG        6.0
                GIT_SHALLOW    TRUE
            )
            FetchContent_MakeAvailable(raylib)
        endif()
        # Enables JPG and JPEG decoding in raylib, which is off by default.
        if(TARGET raylib)
            target_compile_definitions(raylib PRIVATE SUPPORT_FILEFORMAT_JPG=1)
        endif()
        set(OLLIN_GRAPHICS_SOURCE src/modules/graphics_module.cpp src/modules/graphics_context.cpp src/modules/graphics_style.cpp src/modules/graphics_shapes.cpp src/modules/graphics3d.cpp src/modules/graphics_camera.cpp src/modules/graphics_light.cpp src/modules/graphics_models.cpp src/modules/graphics_chunks.cpp src/modules/graphics_quat.cpp src/modules/keyboard_module.cpp src/modules/mouse_module.cpp src/modules/image_module.cpp src/modules/ui_module.cpp src/modules/engine_font.cpp src/modules/webcam_stub.cpp src/modules/audio_module.cpp src/modules/sound_output.cpp src/modules/touch_module.cpp src/modules/motion_stub.cpp src/modules/https_engine_stub.cpp)
        set(OLLIN_GRAPHICS_LIB raylib)
        set(OLLIN_GRAPHICS_DEFINES OLLIN_HAS_RAYLIB)
        if(OLLIN_GLES)
            list(APPEND OLLIN_GRAPHICS_DEFINES OLLIN_GLES)
            # raylib's SDL platform links SDL only: the GLES entry points are ours to supply.
            list(APPEND OLLIN_GRAPHICS_LIB GLESv2 EGL)
        endif()
    else()
        message(STATUS "Native build with graphics stub (no window). Set -DOLLIN_NATIVE_RAYLIB=ON for raylib.")
        set(OLLIN_GRAPHICS_SOURCE src/modules/graphics_stub.cpp src/modules/image_stub.cpp src/modules/ui_stub.cpp src/modules/webcam_stub.cpp src/modules/audio_stub.cpp src/modules/sound_output_stub.cpp src/modules/touch_stub.cpp src/modules/motion_stub.cpp src/modules/https_engine_stub.cpp)
        set(OLLIN_GRAPHICS_LIB "")
        set(OLLIN_GRAPHICS_DEFINES "")
    endif()

    add_executable(ollin src/main.cpp src/disasm.cpp ${OLLIN_SOURCES} ${OLLIN_GRAPHICS_SOURCE} src/modules/window_module.cpp)
    target_compile_definitions(ollin PRIVATE ${OLLIN_GRAPHICS_DEFINES})
    target_include_directories(ollin PRIVATE src libs)
    target_link_libraries(ollin PRIVATE ${OLLIN_GRAPHICS_LIB})
    if(WIN32)
        target_link_libraries(ollin PRIVATE psapi)   # GetProcessMemoryInfo (mem())
    endif()
    target_compile_options(ollin PRIVATE -Wall -Wextra)

    # The debug engine without a browser (src/debugger.h), for its tests: tests/check_debugger.sh builds and drives it.
    add_executable(ollin_debug EXCLUDE_FROM_ALL src/main.cpp src/disasm.cpp src/debugger.cpp src/debug_expression.cpp ${OLLIN_SOURCES} ${OLLIN_GRAPHICS_SOURCE} src/modules/window_module.cpp)
    target_compile_definitions(ollin_debug PRIVATE OLLIN_DEBUGGER ${OLLIN_GRAPHICS_DEFINES})
    target_include_directories(ollin_debug PRIVATE src libs)
    target_link_libraries(ollin_debug PRIVATE ${OLLIN_GRAPHICS_LIB})
    target_compile_options(ollin_debug PRIVATE -Wall -Wextra)

    # Unit tests of the units no script can reach on its own (tests/check_unit.sh builds and runs it).
    add_executable(unit_tests EXCLUDE_FROM_ALL tests/unit/paths_test.cpp tests/unit/frame_rate_test.cpp tests/unit/ui_text_edit_test.cpp tests/unit/rng_test.cpp tests/unit/sound_stream_test.cpp src/modules/sound_stream.cpp src/paths.cpp src/source_registry.cpp)
    target_include_directories(unit_tests PRIVATE src)
    target_compile_options(unit_tests PRIVATE -Wall -Wextra)
    if(CMAKE_BUILD_TYPE STREQUAL "Debug")
        set_source_files_properties(src/vm.cpp PROPERTIES COMPILE_OPTIONS "-Og")
    elseif(CMAKE_CXX_COMPILER_ID STREQUAL "GNU")
        # run_goto is one giant function whose handlers all share a handful of callee-saved registers, and GCC's default
        # register allocator (regional) is BISTABLE on it: adding or removing code in ANY handler, however far from the hot
        # paths, can make it spill the pointer to the frame's registers (R) and cost every handler a load — measured, +2 to
        # +4 % of instructions on fib, loop, array and float when the coroutines were added, and the same swing from changes
        # that touched nothing the benchmark runs. One region over the whole function keeps R in a register whatever the
        # handlers contain: the same benchmarks back within 0.6 % of the figures before the change, fib and closures below.
        # GCC only: the option does not exist in clang.
        set(VM_GCC_OPTIONS -fira-region=one)
        # x86-64 also pushes the stack arguments of a call with more than six (push_frame has seven, `this` included),
        # which moves rsp inside run_goto, so GCC keeps rbp as a FRAME POINTER and the function has one callee-saved
        # register fewer than it could. -maccumulate-outgoing-args reserves the argument area once, in the prologue, and
        # rbp is a register again. Measured against the build without it, same machine, minimum of 15 alternated runs:
        # time fib -9.8 %, loop -12.6 %, calls -7.3 %; instructions fib -5.2 %, loop -2.5 %, calls -3.8 %. The WASM
        # build (clang) has no such frame pointer and does not use this.
        if(CMAKE_SYSTEM_PROCESSOR MATCHES "x86_64|AMD64")
            list(APPEND VM_GCC_OPTIONS -maccumulate-outgoing-args)
        endif()
        set_source_files_properties(src/vm.cpp PROPERTIES COMPILE_OPTIONS "${VM_GCC_OPTIONS}")
    endif()

    find_program(EMCC emcc)
    if(EMCC)
        set(WASM_SOURCES ${OLLIN_SOURCES} src/wasm_main.cpp src/debugger.cpp src/debug_expression.cpp src/modules/graphics_module.cpp src/modules/graphics_context.cpp src/modules/graphics_style.cpp src/modules/graphics_shapes.cpp src/modules/graphics3d.cpp src/modules/graphics_camera.cpp src/modules/graphics_light.cpp src/modules/graphics_models.cpp src/modules/graphics_chunks.cpp src/modules/graphics_quat.cpp src/modules/keyboard_module.cpp src/modules/mouse_module.cpp src/modules/window_module.cpp src/modules/image_module.cpp src/modules/ui_module.cpp src/modules/engine_font.cpp src/modules/audio_module.cpp src/modules/sound_output.cpp src/modules/touch_module.cpp src/modules/motion_module.cpp src/modules/https_engine_web.cpp)
        # The HEADERS too: the engine's types and its instruction format live there, so a change
        # confined to them left the SERVED artefact built from the previous sources — silently,
        # since the target reported itself up to date. Globbed, and at configure time only: the
        # list is a dependency of a custom command, not the source list of a target.
        file(GLOB_RECURSE WASM_HEADERS CONFIGURE_DEPENDS src/*.h)
        add_custom_command(
            OUTPUT  ${CMAKE_CURRENT_SOURCE_DIR}/docs/wasm/ollin.wasm
            DEPENDS ${WASM_SOURCES} ${WASM_HEADERS}
            COMMAND bash ${CMAKE_CURRENT_SOURCE_DIR}/tools/build-wasm.sh
            WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
            COMMENT "Building WASM"
        )
        add_custom_target(wasm ALL
            DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/docs/wasm/ollin.wasm ollin
        )
    endif()
endif()
