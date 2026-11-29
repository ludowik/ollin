## The SOUND of backgammon: a few short buffers computed once at startup, so that nothing is calculated while one plays.

import "../lib/gamekit.ol"

global sndDice    = nil
global sndChecker = nil
global sndHit     = nil
global sndOff     = nil
global sndWin     = nil
global sndLose    = nil
global sndClick   = nil

func buildSounds()
    sndDice = sound.generate(0.3, func(t)
        var clacks = math.floor(t * 40) % 3 == 0 and 1 or 0.35
        return (math.rand() * 2 - 1) * math.exp(-(t * 40 % 1) * 6) * clacks * (1 - t / 0.3) * 0.7
    end).volume(0.2)
    sndChecker = sound.generate(0.09, func(t)
        return (math.sin(t * math.TAU * 170) * 0.8 + (math.rand() * 2 - 1) * 0.3) * math.exp(-t * 55)
    end).volume(0.25)
    sndHit = sound.generate(0.22, func(t)
        return (math.sin(t * math.TAU * (130 - 60 * t)) * 0.9 + (math.rand() * 2 - 1) * 0.4) * math.exp(-t * 18)
    end).volume(0.3)
    sndOff = sound.tone(880, 0.06, "triangle").envelope(0.002, 0.02, 0.3, 0.03).volume(0.1)
    sndWin = arpeggioSound(0.8, 330, 82.5, 6, 2.2).volume(0.2)
    sndLose = arpeggioSound(0.8, 300, -50, 5, 2.4).volume(0.2)
    sndClick = clickSound()
end
