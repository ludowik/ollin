## What the tests of the games on a course (course.ol) share. Imported with "../lib/course_testlib.ol".

func near(a, b, margin = 0.001)
    return math.abs(a - b) <= margin
end

func eventsOf(run)
    return run.events.map(func(e) return e.name end)
end

## The run that `make(number)` gives over a small map of the test's own, with the fields `more`, which is among the `levels` of the game only meanwhile.
func runOver(levels, map, more, make)
    var level = {name: {fr: "", en: ""}, gold: 1, silver: 2, map: map}
    for name, value in more do
        level[name] = value
    end
    levels.push(level)
    var run = make(#levels)
    levels.pop()
    return run
end
