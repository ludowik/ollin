## What the programs of the machine have saved, on tape or on disk.

import "tape.ol"
import "../lib/diskstore.ol"
import "../lib/tapestore.ol"

tapeValid = func(bytes) return tapeInfo(bytes) <> nil end
tapeLibrary = savedTape
