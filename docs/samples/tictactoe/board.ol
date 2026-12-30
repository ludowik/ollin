## The rules of tic-tac-toe, with no screen: the grid, the legal moves and the lines of three. The squares are numbered 1 to 9, from the top left, a line after the other; the
## marks of each player are one integer, a bit per square, so that a line is a mask.

const SIZE = 3
const CELLS = SIZE * SIZE
const LINES = [[1, 2, 3], [4, 5, 6], [7, 8, 9], [1, 4, 7], [2, 5, 8], [3, 6, 9], [1, 5, 9], [3, 5, 7]]

func bitOf(cell)
    return 1 << (cell - 1)
end

func makeMasks()
    return LINES.map(func(line) return bitOf(line[1]) | bitOf(line[2]) | bitOf(line[3]) end)
end

const LINE_MASKS = makeMasks()

func newBoard()
    return {mine: [0, 0], count: 0, moves: []}
end

## The player whose turn it is: 1, the crosses, begins.
func toMove(b)
    return b.count % 2 + 1
end

func isFree(b, cell)
    return ((b.mine[1] | b.mine[2]) & bitOf(cell)) == 0
end

func canPlay(b, cell)
    return typeof(cell) == "int" and cell >= 1 and cell <= CELLS and isFree(b, cell)
end

func openMoves(b)
    var list = []
    for cell = 1, CELLS do
        if isFree(b, cell) then
            list.push(cell)
        end
    end
    return list
end

func playMove(b, cell)
    var who = toMove(b)
    b.mine[who] = b.mine[who] | bitOf(cell)
    b.count += 1
    b.moves.push(cell)
end

func undo(b)
    if b.count == 0 then
        return nil
    end
    var cell = b.moves.pop()
    b.count -= 1
    var who = toMove(b)
    b.mine[who] = b.mine[who] ~ bitOf(cell)
    return cell
end

func hasLine(bits)
    for mask in LINE_MASKS do
        if (bits & mask) == mask then
            return true
        end
    end
    return false
end

## The player who has a line, 1 or 2, or 0 when nobody has.
func winner(b)
    if hasLine(b.mine[1]) then
        return 1
    elseif hasLine(b.mine[2]) then
        return 2
    end
    return 0
end

func justWon(b)
    return winner(b) <> 0
end

func isFull(b)
    return b.count == CELLS
end

func cellAt(b, cell)
    if (b.mine[1] & bitOf(cell)) <> 0 then
        return 1
    elseif (b.mine[2] & bitOf(cell)) <> 0 then
        return 2
    end
    return 0
end

## The squares of the first line found, or an empty list.
func winningCells(b)
    var who = winner(b)
    if who <> 0 then
        for i, mask in LINE_MASKS do
            if (b.mine[who] & mask) == mask then
                return LINES[i]
            end
        end
    end
    return []
end

## The grid that a list of squares makes, or nil when the list is not a game that can have been played.
func replay(list)
    var b = newBoard()
    for cell in list do
        if not canPlay(b, cell) or justWon(b) then
            return nil
        end
        playMove(b, cell)
    end
    return b
end
