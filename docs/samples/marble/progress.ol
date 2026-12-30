## What is kept between two runs: the best time of every level, the level chosen last, and whether the phone is tilted.

import "play.ol"
import "../lib/keep.ol"

const PROGRESS_KEY = "marble"
const PROGRESS_VERSION = 1

global progress = nil

func freshProgress()
    return {v: PROGRESS_VERSION, best: [0].repeat(#LEVELS), level: 1, tilt: false}      ## 0: no time yet
end

func progressValid(t)
    return typeof(t) == "map" and t.v == PROGRESS_VERSION and isWhole(t.level, 1, #LEVELS) and isBool(t.tilt)
        and isArrayOf(t.best, #LEVELS, #LEVELS, func(time) return isNumber(time, 0, TIME_MAX) end)
end

func loadProgress()
    progress = trusted(data.get(PROGRESS_KEY), progressValid) or freshProgress()
end

func saveProgress()
    data.set(PROGRESS_KEY, progress)
end

## A level opens once the one before it has been finished.
func isOpen(number)
    return number == 1 or progress.best[number - 1] > 0
end

func starsOf(number)
    var best = progress.best[number]
    return if best > 0 then starsFor(LEVELS[number], best) else 0
end

func allStars()
    var sum = 0
    for i = 1, #LEVELS do
        sum += starsOf(i)
    end
    return sum
end

## Keeps the time of a level that was finished. Whether it beats the one before.
func countTime(number, time)
    var best = progress.best[number]
    var better = best == 0 or time < best
    if better then
        progress.best[number] = time
    end
    saveProgress()
    return better
end
