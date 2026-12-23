--!strict
-- Keeps players off the layers they haven't opened: their own floors there are sealed, and the public ledge of a layer
-- is only for those who have reached it (see docs/design/game-design.md). Someone who ends up standing on one anyway,
-- such as after a fall down the shaft, is put back on their deepest open floor. No Roblox APIs, so the tests run it.
--
--   local count, move = Sealed.watch(count, Sealed.isOff(WorldConfig.floorOfY(y), unlocked, grounded))

local WorldConfig = require("../WorldConfig")

local Sealed = {}

-- How many checks in a row someone has to be found there before they're moved: a fall that lands for a moment and
-- goes on down the shaft doesn't count.
Sealed.CHECKS = 2
-- How often the server looks.
Sealed.CHECK_SECONDS = 0.5

-- Whether someone standing on `floor` (0 is the Top Level, past the last layer is the pool) is somewhere they haven't
-- opened. `grounded` is whether they are standing on something rather than falling.
function Sealed.isOff(floor: number, unlocked: number, grounded: boolean): boolean
	return grounded and floor > math.max(unlocked, 1) and floor <= WorldConfig.LAYER_COUNT
end

-- Whether a layer's public ledge is solid for someone who has opened down to `unlocked`. Their client lets them fall
-- through deeper ones, so a dive down the shaft can't land them there.
function Sealed.ledgeOpen(layer: number, unlocked: number): boolean
	return layer <= math.max(unlocked, 1)
end

-- Counts the checks in a row that found them off: the new count, and whether to move them now.
function Sealed.watch(count: number, off: boolean): (number, boolean)
	if not off then
		return 0, false
	end
	local next = count + 1
	if next >= Sealed.CHECKS then
		return 0, true
	end
	return next, false
end

return Sealed
