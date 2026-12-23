## What a player did, to undo it and do it again: a game adds each step it plays and asks for the one to take back or to replay. What a step is belongs to the
## game, which alone knows how to apply it both ways; made of numbers, texts, arrays and maps, `past` and `future` go through `data` as they are.
## Imported with a path relative to the importing file, "../lib/history.ol".

class History
    func init(past = nil, future = nil)
        self.past = past or []
        self.future = future or []
    end

    ## A step has just been played: what had been undone can no longer be done again.
    func add(step)
        self.past.push(step)
        self.future = []
    end

    ## The step to take back, or nil when there is none.
    func undo()
        return shiftStep(self.past, self.future)
    end

    ## The step to play again, or nil when there is none.
    func redo()
        return shiftStep(self.future, self.past)
    end
end

func shiftStep(source, target)
    if #source == 0 then
        return nil
    end
    var step = source.pop()
    target.push(step)
    return step
end
