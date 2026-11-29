## gfx.noLoop, gfx.loop and gfx.redraw: whether draw() is called on every frame. update() goes on all the while, a program starts with one
## draw() owed (so a noLoop() in setup() still paints once), and redraw() asks for ONE call, in the frame it is asked in when draw() has not
## run yet. A frame loop needs a window: it runs under Xvfb (tests/run_gfx.sh) and ends with gfx.quit().

global frames = 0       ## frames run, counted in update()
global drawn = 0        ## calls of draw()
global mark = 0
global stopInDraw = false

func setup()
    gfx.noLoop()
end

func update(dt)
    frames += 1
    if frames == 4 then
        assert(drawn == 1, "noLoop() in setup() still gets the first draw(), and no more: {drawn}")
        mark = drawn
        gfx.redraw()
    elseif frames == 6 then
        assert(drawn == mark + 1, "redraw() gives exactly one draw(): {drawn - mark}")
        mark = drawn
        gfx.loop()
    elseif frames == 10 then
        assert(drawn - mark == 4, "with the loop back, draw() runs on every frame: {drawn - mark}")
        gfx.noLoop()                    ## update() comes before draw(): this frame's draw() is already skipped
        mark = drawn
    elseif frames == 12 then
        assert(drawn == mark, "noLoop() from update() takes effect in its own frame: {drawn - mark}")
        gfx.redraw()
        gfx.redraw()
    elseif frames == 14 then
        assert(drawn - mark == 1, "two redraw() in a frame are still one draw(): {drawn - mark}")
        mark = drawn
        stopInDraw = true
        gfx.loop()
    elseif frames == 17 then
        assert(drawn - mark == 1, "a draw() that calls noLoop() ends its own frame, and is the last: {drawn - mark}")
        mark = drawn
        stopInDraw = false
        gfx.canvas(200, 100)            ## a new render target is blank: the engine owes a draw() for it, with the loop stopped
    elseif frames == 20 then
        assert(drawn - mark == 1, "a new canvas gets exactly one draw() while the loop is stopped: {drawn - mark}")
        gfx.quit()
    end
end

func draw()
    drawn += 1
    gfx.clear(0.1)
    if stopInDraw then
        gfx.noLoop()
    end
end
