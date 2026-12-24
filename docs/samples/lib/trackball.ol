## A REUSABLE "trackball" rotation: dragging with the mouse or a finger turns a scene or an
## object, with no gimbal lock, by composing quaternions.
##
##   orient()  gives the current orientation quaternion, to pass to gfx.rotateQuat
##   dragging  → true while dragging, so an automatic rotation can be suspended
##   spin(dxDeg, dyDeg)          turns it directly, for the keyboard or any other source
##   idle(dt, degreesPerSecond)  a gentle rotation at rest, to be called from update(dt)
##   reset()   back to the starting orientation, for a "recentre the view" gesture
##
## Wiring on the host program's side. A CLASS cannot receive a callback — nothing subscribes an
## object to the engine — so an instance needs three relays:
##
##   import "../lib/trackball.ol"   ## from a sample kept in its own directory
##   global ball = Trackball()      ## Trackball(cam) for a camera that does not look straight along -z
##   func mouse.pressed(x, y)  ball.press(x, y) end
##   func mouse.moved(x, y)    ball.move(x, y)  end
##   func mouse.released(x, y) ball.release()   end
##   ## in draw(): gfx.rotateQuat(ball.orient())

class Trackball
    ## `camera` is the one the object is seen by: the drag turns around the horizontal and the vertical of ITS
    ## screen. Without one they are the axes x and y of the world.
    func init(camera, sensitivity)
        self.camera = camera
        self.q = gfx.quat()
        self.dragging = false
        self.lastx = 0
        self.lasty = 0
        ## Degrees of rotation per pixel dragged. The default only applies in the ABSENCE
        ## of an argument: `or` would also override 0, which deliberately freezes the
        ## rotation (zero is false in Ollin).
        self.sensitivity = 0.5
        if sensitivity <> nil then
            self.sensitivity = sensitivity
        end
    end

    func orient()
        return self.q
    end

    ## Back to the orientation of the first frame. The drag is released as well: a reset triggered
    ## in the middle of one would otherwise keep turning from the old reference point.
    func reset()
        self.q = gfx.quat()
        self.dragging = false
    end

    func press(x, y)
        self.dragging = true
        self.lastx = x
        self.lasty = y
    end

    func release()
        self.dragging = false
    end

    func move(x, y)
        if not self.dragging then
            return
        end
        var dx = (x - self.lastx) * self.sensitivity
        var dy = (y - self.lasty) * self.sensitivity
        self.lastx = x
        self.lasty = y
        self.spin(dx, dy)
    end

    ## Turns it by an amount given in DEGREES, whatever the source: a drag converts pixels into
    ## degrees and calls this, the arrow keys give a speed times the time step. dx turns around the
    ## vertical of the screen and dy around its horizontal, composed on the LEFT, so the rotation
    ## follows the gesture whatever the orientation already reached.
    func spin(dx, dy)
        var up = {x: 0, y: 1, z: 0}
        var right = {x: 1, y: 0, z: 0}
        if self.camera <> nil then
            up = self.camera.getUp()
            right = self.camera.getRight()
        end
        var turn = gfx.quatAxis(up.x, up.y, up.z, dx).mul(gfx.quatAxis(right.x, right.y, right.z, dy))
        self.q = turn.mul(self.q)
    end

    ## A gentle rotation while the user is not dragging; it does nothing during a drag.
    ## The time step is an ARGUMENT: what advances state belongs to update(dt), and a library that
    ## read the deltaTime global would teach the opposite of what the examples show.
    func idle(dt, degreesPerSecond)
        if self.dragging then
            return
        end
        self.q = gfx.quatAxis(0, 1, 0, dt * degreesPerSecond).mul(self.q)
    end
end
