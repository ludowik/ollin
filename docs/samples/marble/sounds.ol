## The sounds: one for each event of a run that is heard (play.ol), and the murmur of the ball that rolls.

import "../lib/gamekit.ol"

global sounds = {}
global rolling = nil

func buildSounds()
    sounds.thud = thudSound(0.12, 190, 500, 0.7, 0.25, 40)
    sounds.fall = thudSound(0.7, 620, 330, 0.4, 0, 3)
    sounds.spring = thudSound(0.35, 240, -700, 0.6, 0, 7)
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
end

## The faster the ball, the higher and the louder; nothing in the air.
func rollSound(speed, grounded)
    if rolling <> nil then
        rolling.freq(45 + speed * 14).volume(if grounded then math.min(speed * 0.012, 0.09) else 0.0)
    end
end
