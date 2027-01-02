## The sounds of the marble, one for each event of a run that is heard (play.ol).

import "../lib/coursesounds.ol"

func buildSounds()
    buildCourseSounds()
    sounds.fall = thudSound(0.7, 620, 330, 0.4, 0, 3)
    sounds.spring = thudSound(0.35, 240, -700, 0.6, 0, 7)
    sounds.crack = thudSound(0.1, 320, 900, 0.3, 0.5, 45)
    sounds.check = arpeggioSound(0.3, 520, 260, 8, 8)
end
