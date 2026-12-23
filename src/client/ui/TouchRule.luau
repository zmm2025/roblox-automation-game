--!strict
-- How big an area a button takes touches over. A finger needs at least 44 by 44 points, so a button drawn smaller than
-- that takes them over more than is drawn: an area of that size, with what is drawn in its middle. It never reaches over
-- anything else that can be pressed. Between two small buttons each has the space out to the middle of the gap, and a
-- small one beside a big one has the whole gap. What it can't have on one side it has on the other, where there is room.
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

-- The area that something drawn at `drawn` takes touches over. `others` is everything else that can be pressed, and
-- `inside` is what cuts it off: the screen, or the list it is in.
function TouchRule.area(drawn: Box, others: { Box }, inside: Box?): Box
	local limit: Box = if inside
		then table.clone(inside)
		else { left = -math.huge, top = -math.huge, right = math.huge, bottom = math.huge }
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
	local left, right = grow(drawn.left, drawn.right, limit.left, limit.right)
	local top, bottom = grow(drawn.top, drawn.bottom, limit.top, limit.bottom)
	return { left = left, top = top, right = right, bottom = bottom }
end

return TouchRule
