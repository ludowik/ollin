## The sounds of the mini-golf, one for each event of a hole that is heard (play.ol).

import "../lib/coursesounds.ol"

func buildSounds()
    buildCourseSounds()
    sounds.strike = thudSound(0.08, 900, 2500, 0.6, 0.3, 60)
    sounds.splash = thudSound(0.5, 300, 250, 0.2, 0.6, 8)
end
