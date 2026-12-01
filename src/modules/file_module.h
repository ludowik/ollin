#pragma once
#include <cstdint>
#include <string>
#include <vector>

// The bytes of the files a program asks the `file` module for, handed over by the HOST under the name the script
// writes (the browser has no directory to look in: the page reads the file, then hands it over). A name found here
// wins over a file on disk; the host empties the table before each run, so a program never reads what the previous
// one was given.
void file_preload(const std::string& name, std::vector<uint8_t> bytes);
void file_preload_reset();
