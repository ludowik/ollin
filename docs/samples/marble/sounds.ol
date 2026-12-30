## The sounds: one for each event of a run (play.ol), and the murmur of the ball that rolls.

import "../lib/gamekit.ol"

global sounds = {}
global rolling = nil

func buildSounds()
    sounds.thud = thudSound(0.12, 190, 500, 0.7, 0.25, 40)
    sounds.fall = sound.generate(0.7, func(t) return math.sin(math.TAU * (620 * t - 330 * t * t)) * math.exp(-t * 3) * 0.4 end)
    sounds.spring = sound.generate(0.35, func(t) return math.sin(math.TAU * (240 * t + 700 * t * t)) * math.exp(-t * 7) * 0.6 end)
    sounds.crack = thudSound(0.1, 320, 900, 0.3, 0.5, 45)
    sounds.check = arpeggioSound(0.3, 520, 260, 8, 8)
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
    events.clear()
end

## The faster the ball, the higher and the louder; nothing in the air.
func rollSound(speed, grounded)
    if rolling <> nil then
        rolling.freq(45 + speed * 14).volume(if grounded then math.min(speed * 0.012, 0.09) else 0.0)
    end
end
