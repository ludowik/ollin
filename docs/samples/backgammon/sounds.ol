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
    sndWin = sound.generate(0.8, func(t)
        var f = 330 * (1 + math.floor(t * 6) * 0.25)
        return math.sin(t * math.TAU * f) * math.exp(-t * 2.2)
    end).volume(0.2)
    sndLose = sound.generate(0.8, func(t)
        var f = 300 - 50 * math.floor(t * 5)
        return math.sin(t * math.TAU * f) * math.exp(-t * 2.4)
    end).volume(0.2)
    sndClick = sound.tone(640, 0.04, "square").envelope(0.002, 0.01, 0.4, 0.015).volume(0.1)
end
