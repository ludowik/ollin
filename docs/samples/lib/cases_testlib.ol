## The files of single-instruction cases that the processors are checked against (sm83_cases.bin, z80_cases.bin): `openCases` reads one, and the others take what comes next in it.

import "bytes.ol"

global caseBytes = []
global casePos = 1

func openCases(name)
    caseBytes = file.read(name)
    casePos = 1
end

func moreCases()
    return casePos <= #caseBytes
end

func u8()
    casePos += 1
    return caseBytes[casePos - 1]
end

func u16()
    casePos += 2
    return word16(caseBytes, casePos - 2)
end

## The bytes of memory a case touches: a count, then the address and the value of each.
func readRam()
    var list = []
    for k = 1, u8() do
        var a = u16()
        list.push([a, u8()])
    end
    return list
end
