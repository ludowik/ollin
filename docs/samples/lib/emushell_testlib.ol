## The machine that emushell_test.ol runs the shell against: the three names the shell asks of a machine, and a record of what it was asked.

const CPU_HZ = 1000
global totalCycles = 0
global ran = []
global fail = false
func runSession(budget)
    ran.push(budget)
    totalCycles += budget
    if fail then
        throw "the machine broke"
    end
end

global kept = 0                 ## how many times the state was asked for
global restores = 0             ## and put back

func sessionState()
    kept += 1
    return {n: kept}
end

func sessionStateValid(state)
    return typeof(state) == "map"
end

func sessionRestore(state)
    restores += 1
end
