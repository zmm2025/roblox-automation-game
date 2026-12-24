--!strict
-- How big an area a button takes touches over. A finger needs at least 44 by 44 points, so a button drawn smaller than
-- that takes them over more than is drawn: an area of that size, with what is drawn in its middle. It never reaches over
-- anything else that can be pressed. Between two small buttons each has the space out to the middle of the gap, and a
-- small one beside a big one has the whole gap. What it can't have on one side it has on the other, where there is room.
-- In a list it ends where the list does, and a button that is mostly scrolled out of sight has none at all.
-- Pure, so that it can be tested. In points, which are Roblox's pixels on a phone.
--   local area = TouchRule.area(drawn, others, { left = 0, top = 0, right = 667, bottom = 375 })

export type Box = { left: number, top: number, right: number, bottom: number }

local TouchRule = {}

-- The least a button takes touches over, each way.
TouchRule.LEAST = 44

-- Whether it is drawn smaller than that, either way.
function TouchRule.isSmall(box: Box): boolean
	return box.right - box.left < TouchRule.LEAST or box.bottom - box.top < TouchRule.LEAST
end

-- Where two boxes overlap. When they don't, the box that comes out ends before it starts, and nothing is inside it.
function TouchRule.both(box: Box, other: Box?): Box
	return if other
		then {
			left = math.max(box.left, other.left),
			top = math.max(box.top, other.top),
			right = math.min(box.right, other.right),
			bottom = math.min(box.bottom, other.bottom),
		}
		else box
end

-- What can be seen of a box inside what cuts it off, or nil when none of it can.
function TouchRule.cut(box: Box, inside: Box?): Box?
	local seen = TouchRule.both(box, inside)
	return if seen.right > seen.left and seen.bottom > seen.top then seen else nil
end

-- What can be seen of a button when that is at least half of it, or nil. A tap round one that is mostly out of sight
-- would press something the player isn't looking at.
function TouchRule.inSight(box: Box, inside: Box?): Box?
	local seen = TouchRule.cut(box, inside)
	if seen == nil then
		return nil
	end
	local shown = (seen.right - seen.left) * (seen.bottom - seen.top)
	return if shown * 2 >= (box.right - box.left) * (box.bottom - box.top) then seen else nil
end

-- Whether a button's height a moment ago, or the one it came to rest at, is its height now, to within a share of it.
function TouchRule.isSame(before: number?, now: number, share: number): boolean
	return before ~= nil and math.abs(now - before) <= now * share
end

local function contains(outer: Box, inner: Box): boolean
	return outer.left <= inner.left
		and outer.top <= inner.top
		and outer.right >= inner.right
		and outer.bottom >= inner.bottom
end

-- One way across: from `low` to `high`, grown to the least about its middle, inside the limits.
local function grow(low: number, high: number, least: number, most: number): (number, number)
	local wanted = TouchRule.LEAST
	if high - low >= wanted then
		return low, high
	end
	-- What is drawn always counts, even the part of it past a limit.
	least, most = math.min(least, low), math.max(most, high)
	if most - least <= wanted then
		return least, most
	end
	local from = math.clamp((low + high - wanted) / 2, least, most - wanted)
	return from, from + wanted
end

-- The same for something in a list from `first` to `last`. Whole in it, it grows away from the list's edge. Half out of
-- it, it grows as it would in the middle of the list, and what is past the edge is lost.
local function growIn(
	low: number,
	high: number,
	least: number,
	most: number,
	first: number,
	last: number
): (number, number)
	if low >= first and high <= last then
		return grow(low, high, math.max(least, first), math.min(most, last))
	end
	local from, to = grow(low, high, least, most)
	return math.max(from, first), math.min(to, last)
end

-- The area that something drawn at `drawn` takes touches over, or nil for none. `others` is what can be seen of
-- everything else that can be pressed, and `inside` is what cuts it off: the screen, or the list it is in.
function TouchRule.area(drawn: Box, others: { Box }, inside: Box?): Box?
	if TouchRule.inSight(drawn, inside) == nil then
		return nil
	end
	local limit: Box = { left = -math.huge, top = -math.huge, right = math.huge, bottom = math.huge }
	local list = inside or table.clone(limit)
	for _, other in others do
		-- A card that a button is on doesn't hold the button back, nor does a button that is on it.
		if contains(other, drawn) or contains(drawn, other) then
			continue
		end
		local across = math.max(other.left - drawn.right, drawn.left - other.right)
		local down = math.max(other.top - drawn.bottom, drawn.top - other.bottom)
		if math.max(across, down) < 0 or math.max(across, down) >= TouchRule.LEAST then
			-- One over the other, where the one in front takes the touch, or too far off to matter.
			continue
		end
		-- The way they are further apart is the way they are kept apart.
		if across >= down then
			local share = if other.right - other.left < TouchRule.LEAST then across / 2 else across
			if other.left >= drawn.right then
				limit.right = math.min(limit.right, drawn.right + share)
			else
				limit.left = math.max(limit.left, drawn.left - share)
			end
		else
			local share = if other.bottom - other.top < TouchRule.LEAST then down / 2 else down
			if other.top >= drawn.bottom then
				limit.bottom = math.min(limit.bottom, drawn.bottom + share)
			else
				limit.top = math.max(limit.top, drawn.top - share)
			end
		end
	end
	local left, right = growIn(drawn.left, drawn.right, limit.left, limit.right, list.left, list.right)
	local top, bottom = growIn(drawn.top, drawn.bottom, limit.top, limit.bottom, list.top, list.bottom)
	return { left = left, top = top, right = right, bottom = bottom }
end

return TouchRule
