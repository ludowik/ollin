import "debugger_library.ol"
var box = {}
func box.open()
    return double(4)
end
var opened = box.open()
global kept, sides = 0, [1, 2]
func same(v)
    return v
end
func setup()
    kept = same(0)
    sides[1] = 1
    opened = 8
    var none = nil
    box.size, kept = 3, 0
    kept = 1
end
