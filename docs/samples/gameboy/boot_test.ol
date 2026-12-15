## The boot picture and its chime (gameboy/boot.ol): when the name is at rest, what the chime sounds like and when it ends, and what is given to the sound stream.

import "machine.ol"
import "boot.ol"
import "../lib/emu_testlib.ol"

check("the name starts above the screen", bootSlide(0), 0)
check("it is at rest when the slide is over", bootSlide(BOOT_SLIDE), 1)
check("and stays there", bootSlide(BOOT_SLIDE + 1), 1)
check("it slows down as it arrives", bootSlide(BOOT_SLIDE * 0.9) - bootSlide(BOOT_SLIDE * 0.8) < bootSlide(BOOT_SLIDE * 0.2) - bootSlide(BOOT_SLIDE * 0.1), true)

check("there is no sound while the name slides", bootSample(100), 0)
var first = BOOT_SLIDE * BOOT_RATE
var sound = 0.0
for n = first, first + 0.2 * BOOT_RATE do
    sound = math.max(sound, math.abs(bootSample(n)))
end
check("the chime sounds as the name stops", sound > 0.1, true)
check("and not louder than its level", sound <= CHIME_LEVEL + 0.0001, true)
var chime = CHIME_NOTES[1][2] + CHIME_NOTES[2][2]
check("it is over before the picture is", BOOT_SLIDE + chime < BOOT_SECONDS, true)
check("and silent after it", bootSample((BOOT_SLIDE + chime + 0.01) * BOOT_RATE), 0)
check("a note fades out at its end, so that it does not click", math.abs(bootSample(first + (CHIME_NOTES[1][2] - 0.001) * BOOT_RATE)) < 0.02, true)

bootStart()
check("the boot picture shows from the start", bootShowing(), true)
bootT = 0.5
check("the samples owed are those of the time that went by", #bootTake(), 0.5 * BOOT_RATE)
check("and are given once", #bootTake(), 0)
bootSkip()
check("a skip ends it", bootShowing(), false)

bootStart()
var stream = {queued: func() return 0 end, write: func(s) end}
bootTick(0.1, stream)
check("a tick moves the time on", bootT, 0.1)
bootTick(BOOT_SECONDS, stream)
check("and ends the picture when its time is up", bootShowing(), false)

print("gameboy boot: ALL GREEN")
