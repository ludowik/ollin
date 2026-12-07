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
