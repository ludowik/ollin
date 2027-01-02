## The sounds of a ball on a course (course.ol): one for each event of a run that is heard, and the murmur of the ball that rolls. A game adds its own to `sounds`, under the name of the event.
## Imported with "../lib/coursesounds.ol".

import "gamekit.ol"

global sounds = {}
global rolling = nil

func buildCourseSounds()
    sounds.thud = thudSound(0.12, 190, 500, 0.7, 0.25, 40)
    sounds.goal = arpeggioSound(0.9, 520, 130, 9, 3)
    rolling = sound.triangle(60).volume(0.0)
    rolling.start()
end

func playEvents(events)
    for event in events do
        var snd = sounds[event.name]
        if snd <> nil then
            snd.volume(math.clamp(if event.name == "thud" then event.strength / 12 else 0.4, 0.05, 0.5)).play()
        end
    end
end

## The faster the ball, the higher and the louder; nothing in the air.
func rollSound(speed, grounded)
    if rolling <> nil then
        rolling.freq(45 + speed * 14).volume(if grounded then math.min(speed * 0.012, 0.09) else 0.0)
    end
end
