#pragma once
#include "value.h"
#include <string>

// The `data` module: key-value persistence, PROJECT-scoped (isolated) and GLOBAL (shared).
// Write-through persistence:
//   WASM  → the browser's database, one record per key (through window.__ollinData, docs/lib/pg-data.js)
//   native: a JSON sidecar file
Value make_data_module();

#ifdef __EMSCRIPTEN__
// The JS host fills the store before each execute (embind "dataReset" and "dataPut"): scope 0 is the project,
// 1 the shared data, and `encoded` what window.__ollinData.save was given for that key.
void data_reset();
void data_put(int scope, const std::string& key, const std::string& encoded);
#else
// Native: sets the sidecar files — project next to the script, global in the home directory —
// and loads their contents. Writes (set, delete, clear) rewrite those files.
void data_set_native_paths(const std::string& project_file, const std::string& global_file);
#endif
