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
        var clacks = if math.floor(t * 40) % 3 == 0 then 1 else 0.35
        return (math.rand() * 2 - 1) * math.exp(-(t * 40 % 1) * 6) * clacks * (1 - t / 0.3) * 0.7
    end).volume(0.2)
    sndChecker = thudSound(0.09, 170, 0, 0.8, 0.3, 55).volume(0.25)
    sndHit = thudSound(0.22, 130, 60, 0.9, 0.4, 18).volume(0.3)
    sndOff = sound.tone(880, 0.06, "triangle").envelope(0.002, 0.02, 0.3, 0.03).volume(0.1)
    sndWin = arpeggioSound(0.8, 330, 82.5, 6, 2.2).volume(0.2)
    sndLose = arpeggioSound(0.8, 300, -50, 5, 2.4).volume(0.2)
    sndClick = clickSound()
end
