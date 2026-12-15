## The bus the SM83 is tested on (sm83_test.ol): 64 KB of plain RAM, and a log of every access with the machine cycle it was made in, and the interrupt-enable register at FFFF.

global mem = [0].repeat(0x10000)
global accessLog = []

func read8(a)
    var v = mem[(a & 0xFFFF) + 1]
    accessLog.push([cpuT >> 2, a & 0xFFFF, v, 1])
    return v
end

func write8(a, v)
    accessLog.push([cpuT >> 2, a & 0xFFFF, v, 2])
    mem[(a & 0xFFFF) + 1] = v
    if (a & 0xFFFF) == 0xFFFF then
        regIE = v
    end
end
