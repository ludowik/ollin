## A steering wheel made of the phone's ROLL: tip the phone like a steering wheel, or like a tray,
## and the steering follows. It turns the angle motion.tilt() reports, in degrees, into a steering
## value in [-1;1] — the same range a joystick's steer() or the arrow keys give.
##
##   import "../lib/tilt.ol"
##   global wheel = Tilt(30, 3)
##   motion.enable()                     ## once, in setup() — iOS asks at the player's next tap
##   ## every frame, once motion.state() is "on":
##   var roll = motion.tilt()
##   steer = wheel.update(deltaTime, roll)
##
## The neutral is the phone's STANDARD position, a roll of 0: the screen's own horizontal axis level,
## as a steering wheel held straight is, in portrait or in landscape alike. Nothing has to be set up
## before driving. `calibrate(roll)` takes another position as straight ahead for a player who holds
## the phone differently, `recentre()` the one it has at the next update (the sensors may not have
## answered yet when it is called), and `reset()` goes back to the standard one. `follow(dt, roll)`,
## called instead of update() while nothing is steered, makes it the way the phone is held, slowly
## enough for the tap that ends the wait not to count; `isLevel(roll)` tells whether the phone is at it, so that it steers nothing.
## `fullLock` is the roll, in degrees from the neutral, that steers fully; `deadZone` the roll
## ignored around the neutral so a hand that is not perfectly still does not wander. Past the dead
## zone the steering rises from 0, not from a step, and the result is smoothed so that a sensor's
## jitter does not reach the wheels.

class Tilt
    func init(fullLock, deadZone, rate)
        if fullLock == nil then
            fullLock = 30.0
        end
        if deadZone == nil then
            deadZone = 3.0
        end
        if rate == nil then
            rate = 12.0
        end
        assert(fullLock > deadZone, "Tilt: fullLock must be larger than deadZone")
        self.fullLock = fullLock
        self.deadZone = deadZone
        self.rate = rate          ## how eagerly the steering follows the roll (math.approach)
        self.neutral = 0.0
        self.steer = 0.0
    end

    func calibrate(roll)
        self.neutral = roll
        self.steer = 0.0          ## no longer what the old neutral made of it
    end

    func recentre()
        self.neutral = nil
    end

    func reset()
        self.neutral = 0.0
    end

    func follow(dt, roll)
        self.calibrate(if self.neutral == nil then roll else math.approach(self.neutral, roll, 4.0, dt))
    end

    func isLevel(roll)
        return self.neutral == nil or math.abs(roll - self.neutral) <= self.deadZone
    end

    func update(dt, roll)
        if self.neutral == nil then
            self.calibrate(roll)
        end
        var offset = roll - self.neutral
        var past = math.max(math.abs(offset) - self.deadZone, 0.0)
        var target = math.clamp(past / (self.fullLock - self.deadZone), 0.0, 1.0)
        if offset < 0 then
            target = -target
        end
        self.steer = math.approach(self.steer, target, self.rate, dt)
        return self.steer
    end
end
