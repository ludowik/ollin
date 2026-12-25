## The bus the Z80 is tested on (z80_test.ol): 64 KB of plain RAM, and the names the core asks of a machine's bus.

import "z80bus.ol"

## The memory is left as it is: a test fills what it needs.
func busMapFlat()
    addrMask = 0xFFFF
end

global writeLog = nil        ## when it is an array, a store is appended to it as "address:value"

func write8(a, v)
    if writeLog <> nil then
        writeLog.push("{a & 0xFFFF}:{v}")
    end
    mem[(a & 0xFFFF) + 1] = v
end
