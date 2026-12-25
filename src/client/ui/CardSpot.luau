--!strict
-- Where the card that says what something is goes (see build/Inspect), so that it never covers the HUD: the cash, the
-- menu, the Core Quest and Rush cards, the notices, the banner and the chips along the top, or the build bar. Pure,
-- so that it can be tested. In design pixels, from HudLayout.
--   local hud = { placed = placed, screen = Viewport.size(), laneWidth = 330 }
--   local spot = CardSpot.building(hud, { x = 300, y = 200 })
--   local spot = CardSpot.beside(hud, { x = 300, y = 120 }, { x = 640, y = 300 })
--   spot.left, spot.top

local HudLayout = require("./HudLayout")

local CardSpot = {}

-- Between the card and what it is about, or the HUD.
CardSpot.GAP = 18
-- From the edges of the screen, and from the HUD.
CardSpot.EDGE = 8

-- `over` is set where the card had to go over the pointer (see CardSpot.pointer), or a picked building's over the HUD
-- because its picker and a notice leave it no room (see CardSpot.building).
export type Spot = { left: number, top: number, over: boolean? }
-- A point or a size.
export type Point = { x: number, y: number }

export type Rect = HudLayout.Rect

-- The HUD the card keeps clear of: where everything is, the size of the screen, which layout it is, how wide the notice
-- lane is, Roblox's jump button if there is one, and anything else that is up, such as the card for something new.
export type Hud = {
	placed: HudLayout.Placed,
	screen: Point,
	compact: boolean,
	laneWidth: number,
	jump: Rect?,
	extra: { Rect }?,
	-- The picker of a Sorter's or a Cargo Tube's choices, while it is open.
	picker: Rect?,
	-- The guide's arrow at a button, all that it covers as it bobs.
	arrow: Rect?,
}

local function rect(left: number, top: number, size: Point): Rect
	return { left = left, top = top, right = left + size.x, bottom = top + size.y }
end

-- Everything the card keeps clear of. The banner's place is kept clear even while no banner shows, so that a card that
-- is up does not cover one when it comes. The menu slides away while building.
function CardSpot.obstacles(hud: Hud): { Rect }
	local placed = hud.placed
	local rects: { Rect } = {}
	for name, one in HudLayout.rects(placed) do
		if not (name == "rail" and placed.bar) then
			table.insert(rects, one)
		end
	end
	for _, one in { placed.guide, placed.beyond, placed.banner, hud.picker } :: { Rect? } do
		if one then
			table.insert(rects, one)
		end
	end
	-- The notices are at the bottom in the middle now, and come in as `extra` while they show (see Lane.newCard).
	-- The bottom-right corner: the hammer, or by touch the jump button and the buttons that fan out round it.
	local look = HudLayout.of(hud.compact)
	local width, height = hud.screen.x, hud.screen.y
	local jump = hud.jump
	if jump then
		table.insert(rects, {
			left = jump.left - look.gap - look.hammer,
			top = jump.top - 2 * (look.hammer + look.gap + 4),
			right = width,
			bottom = height,
		})
	else
		table.insert(rects, {
			left = width - look.margin - look.hammer,
			top = height - look.margin - look.hammer,
			right = width - look.margin,
			bottom = height - look.margin,
		})
	end
	for _, one in (hud.extra or {}) :: { Rect } do
		table.insert(rects, one)
	end
	return rects
end

-- How much of a and b overlap, in square pixels, counting the room kept round b.
local function covered(a: Rect, b: Rect): number
	local edge = CardSpot.EDGE
	local wide = math.min(a.right, b.right + edge) - math.max(a.left, b.left - edge)
	local tall = math.min(a.bottom, b.bottom + edge) - math.max(a.top, b.top - edge)
	return if wide > 0 and tall > 0 then wide * tall else 0
end

-- Where a card at a place is kept: on the screen, under the chips along the top and, unless `inBanner`, the banner.
local function kept(hud: Hud, size: Point, place: Point, inBanner: boolean?): (number, number)
	local placed = hud.placed
	local width, height = hud.screen.x, hud.screen.y
	local chips = placed.chips.top + placed.chips.height
	local topmost = (if inBanner then chips else math.max(chips, placed.banner.bottom)) + CardSpot.EDGE
	local edge = CardSpot.EDGE
	local left = math.clamp(place.x, edge, math.max(edge, width - edge - size.x))
	local top = math.clamp(place.y, topmost, math.max(topmost, height - edge - size.y))
	return left, top
end

-- The first of the places that covers nothing, else the one that covers least, and whether it covers anything. Each is
-- kept as `kept` says.
local function pick(hud: Hud, obstacles: { Rect }, size: Point, places: { Point }): (Spot, boolean)
	local best: Spot? = nil
	local least = math.huge
	for _, place in places do
		local left, top = kept(hud, size, place)
		local spot = rect(left, top, size)
		local cover = 0
		for _, one in obstacles do
			cover += covered(spot, one)
		end
		if cover < least then
			least = cover
			best = { left = left, top = top }
			if cover == 0 then
				break
			end
		end
	end
	return best :: Spot, least > 0
end

-- What is down the left of the screen while building: the cash and the bag, and the tools on a phone. How far down it
-- reaches, and how far right it reaches beside a card from `top` to `bottom`.
local function leftColumn(placed: HudLayout.Placed, top: number, bottom: number): (number, number)
	local right, lowest = 0, 0
	for _, one in { placed.cash, placed.bag, HudLayout.leftTools(placed) } :: { Rect? } do
		if one then
			lowest = math.max(lowest, one.bottom)
			if one.top < bottom and top < one.bottom then
				right = math.max(right, one.right)
			end
		end
	end
	return lowest, right
end

-- Every corner the HUD leaves between any two of its pieces, or by one of them.
local function corners(obstacles: { Rect }, size: Point): { Point }
	local edge = CardSpot.EDGE
	local places: { Point } = {}
	for _, across in obstacles do
		for _, down in obstacles do
			for _, y in { down.bottom + edge, down.top - edge - size.y } do
				table.insert(places, { x = across.right + edge, y = y })
				table.insert(places, { x = across.left - edge - size.x, y = y })
			end
		end
	end
	return places
end

-- On a phone, where something over the build bar leaves little room, such as a picked Sorter's choices: the place
-- furthest left, then lowest, that is clear of the whole HUD, else one clear of all but the banner's place, which is
-- empty but for a few seconds at a time. Nil when there is no such place.
local function leftmost(hud: Hud, size: Point, places: { Point }, obstacles: { Rect }): Spot?
	local all = corners(obstacles, size)
	table.move(places, 1, #places, #all + 1, all)
	for _, inBanner in { false, true } do
		local best: Spot? = nil
		for _, place in all do
			local left, top = kept(hud, size, place, inBanner)
			local spot = rect(left, top, size)
			local isBetter = best == nil or left < best.left or (left == best.left and top > best.top)
			if isBetter then
				for _, one in obstacles do
					if not (inBanner and one == hud.placed.banner) and covered(spot, one) > 0 then
						isBetter = false
						break
					end
				end
			end
			if isBetter then
				best = { left = left, top = top }
			end
		end
		if best then
			return best
		end
	end
	return nil
end

-- While building, for the part in hand or the building picked: low on the left, clear of the middle where the ghost
-- is. In the bottom-left corner where there's room beside the build bar, else at the left edge where the menu was, else
-- just right of what is down the left, over the bar.
--
-- On a phone that can still reach the ghost, so there `ghost`, where the ghost is on the screen, is kept clear before
-- anything else: the card goes to the first of those places clear of it, else beside it, slid along clear of the HUD,
-- covering as little of the HUD as it must. A ghost too big to clear anywhere is covered as little as can be.
-- How far round the middle of a ghost too big to clear the card keeps clear, in design pixels.
local MIDDLE = 30

-- `arrow` is the guide's, for the card to go to one side of or over.
local function forBuilding(hud: Hud, size: Point, ghost: Rect?, arrow: Rect?): Spot
	local placed = hud.placed
	local edge, gap = CardSpot.EDGE, CardSpot.GAP
	local height = hud.screen.y
	local barTop = if placed.bar then placed.bar.top else height
	local overBar = barTop - edge - size.y
	local columnBottom, besideBar = leftColumn(placed, overBar, overBar + size.y)
	local barLeft = if placed.bar then placed.bar.left else besideBar + gap
	local places: { Point } = {
		{ x = edge, y = height - edge - size.y },
		{ x = edge, y = columnBottom + gap },
		{ x = besideBar + gap, y = overBar },
		{ x = barLeft, y = overBar },
	}
	local obstacles = CardSpot.obstacles(hud)
	if arrow then
		table.insert(obstacles, arrow)
		table.insert(places, { x = arrow.right + edge, y = overBar })
		table.insert(places, { x = arrow.left - edge - size.x, y = overBar })
		table.insert(places, { x = besideBar + gap, y = arrow.top - edge - size.y })
		table.insert(places, { x = edge, y = arrow.top - edge - size.y })
	end
	if hud.picker and hud.compact then
		local clear = leftmost(hud, size, places, obstacles)
		if clear then
			return clear
		end
		local spot = pick(hud, obstacles, size, places)
		spot.over = true
		return spot
	elseif ghost == nil or not hud.compact then
		local spot, covers = pick(hud, obstacles, size, places)
		-- On a phone the button that builds a floor again is where the card would go.
		return if covers and hud.compact then leftmost(hud, size, places, obstacles) or spot else spot
	end
	-- Beside the ghost on each side, and slid along every edge of the HUD, nearest the usual places first.
	local first = places[1]
	for _, y in { overBar, ghost.top - gap - size.y, ghost.bottom + gap, first.y } do
		table.insert(places, { x = ghost.right + gap, y = y })
		table.insert(places, { x = ghost.left - gap - size.x, y = y })
	end
	for _, x in { edge, ghost.left - gap - size.x, ghost.right + gap } do
		table.insert(places, { x = x, y = ghost.top - gap - size.y })
		table.insert(places, { x = x, y = ghost.bottom + gap })
	end
	for _, one in obstacles do
		for _, y in { overBar, one.bottom + edge, one.top - edge - size.y } do
			table.insert(places, { x = one.right + edge, y = y })
			table.insert(places, { x = one.left - edge - size.x, y = y })
		end
	end
	-- And in the corners the HUD leaves between any two of its pieces, for a ghost that leaves little room.
	for _, place in corners(obstacles, size) do
		table.insert(places, place)
	end
	-- Clear of the ghost and the HUD first. Where there is no such place, as for a big machine close to the camera, the
	-- card covers as little of the ghost as it can and keeps off its middle, where the cell being built on is, before it
	-- goes over the HUD's buttons, the build bar's slots most of all, which the player taps. Only where that can't be
	-- done either does it go clear of the ghost over the least HUD, or else cover the least ghost.
	local middle = {
		left = (ghost.left + ghost.right) / 2 - MIDDLE,
		top = (ghost.top + ghost.bottom) / 2 - MIDDLE,
		right = (ghost.left + ghost.right) / 2 + MIDDLE,
		bottom = (ghost.top + ghost.bottom) / 2 + MIDDLE,
	}
	local clear: { Point } = {}
	local least, fewest = math.huge, nil :: Point?
	local leastAny, fewestAny: { Point } = math.huge, {}
	for _, place in places do
		local left, top = kept(hud, size, place)
		local spot = rect(left, top, size)
		local cover = covered(spot, ghost)
		local onHud = 0
		for _, one in obstacles do
			onHud += covered(spot, one)
		end
		if cover == 0 then
			if onHud == 0 then
				return { left = left, top = top }
			end
			table.insert(clear, place)
		end
		if onHud == 0 and cover < least and covered(spot, middle) == 0 then
			least, fewest = cover, place
		end
		if cover < leastAny then
			leastAny, fewestAny = cover, { place }
		elseif cover == leastAny then
			table.insert(fewestAny, place)
		end
	end
	if fewest then
		local left, top = kept(hud, size, fewest)
		return { left = left, top = top }
	end
	return (pick(hud, obstacles, size, if #clear > 0 then clear else fewestAny))
end

-- The guide's arrow at a slot has its place before the card, which goes to the nearest of its places that is clear of it.
-- Where that would put the card over more of the HUD or of the ghost, it stays, and the arrow isn't drawn (see
-- GuideView).
function CardSpot.building(hud: Hud, size: Point, ghost: Rect?): Spot
	local plain = forBuilding(hud, size, ghost)
	local arrow = hud.arrow
	if arrow == nil or covered(rect(plain.left, plain.top, size), arrow) == 0 then
		return plain
	end
	local obstacles = CardSpot.obstacles(hud)
	local function cost(spot: Spot): number
		local at, cover = rect(spot.left, spot.top, size), 0
		for _, one in obstacles do
			cover += covered(at, one)
		end
		return cover + (if ghost and hud.compact then covered(at, ghost) else 0)
	end
	local moved = forBuilding(hud, size, ghost, arrow)
	local isClear = covered(rect(moved.left, moved.top, size), arrow) == 0
	return if isClear and cost(moved) <= cost(plain) then moved else plain
end

-- Beside a point on the screen: on its right, else its left, else under or over it, else at a corner of it, else as near
-- it as there's room, slid along clear of the HUD. Never over the point itself.
function CardSpot.beside(hud: Hud, size: Point, point: Point): Spot
	local gap, edge = CardSpot.GAP, CardSpot.EDGE
	local obstacles = CardSpot.obstacles(hud)
	local half = gap / 2
	table.insert(
		obstacles,
		{ left = point.x - half, top = point.y - half, right = point.x + half, bottom = point.y + half }
	)
	local right, left, middle = point.x + gap, point.x - gap - size.x, point.x - size.x / 2
	local below, above, level = point.y + gap, point.y - gap - size.y, point.y - size.y / 2
	local places: { Point } = {
		{ x = right, y = level },
		{ x = left, y = level },
		{ x = middle, y = below },
		{ x = middle, y = above },
		{ x = right, y = below },
		{ x = left, y = below },
		{ x = right, y = above },
		{ x = left, y = above },
	}
	local slid: { Point } = {}
	for _, one in obstacles do
		for _, y in { level, below, above } do
			table.insert(slid, { x = one.right + edge, y = y })
			table.insert(slid, { x = one.left - edge - size.x, y = y })
		end
	end
	local function distance(place: Point): number
		return math.abs(place.x + size.x / 2 - point.x) + math.abs(place.y + size.y / 2 - point.y)
	end
	table.sort(slid, function(a: Point, b: Point): boolean
		return distance(a) < distance(b)
	end)
	table.move(slid, 1, #slid, #places + 1, places)
	return (pick(hud, obstacles, size, places))
end

-- How far down and to the right of the pointer the card sits, outside build mode.
CardSpot.POINTER = { x = 22, y = 24 }

-- Whether a card at a place lies over the pointer, or within `margin` of it.
local function isOver(spot: Rect, point: Point, margin: number): boolean
	return point.x > spot.left - margin
		and point.x < spot.right + margin
		and point.y > spot.top - margin
		and point.y < spot.bottom + margin
end

-- The place nearest to `from` that is off the pointer and clear of the obstacles: on another side of the pointer, slid
-- along the obstacles and the edges of the screen as need be. Nil when no side has room.
local function offPointer(hud: Hud, size: Point, point: Point, from: Point, topmost: number, obstacles: { Rect }): Spot?
	local edge, gap = CardSpot.EDGE, CardSpot.POINTER
	local rightmost, lowest = hud.screen.x - edge - size.x, hud.screen.y - edge - size.y
	local across = { from.x, point.x + gap.x, point.x - gap.x - size.x, edge, rightmost }
	local down = { from.y, point.y + gap.y, point.y - gap.y - size.y, topmost, lowest }
	for _, one in obstacles do
		table.insert(across, one.right + edge)
		table.insert(across, one.left - edge - size.x)
		table.insert(down, one.bottom + edge)
		table.insert(down, one.top - edge - size.y)
	end
	local best: Spot? = nil
	local least = math.huge
	for _, x in across do
		for _, y in down do
			local move = math.abs(x - from.x) + math.abs(y - from.y)
			local isOn = x >= edge and x <= rightmost and y >= topmost and y <= lowest
			if move < least and isOn and not isOver(rect(x, y, size), point, edge) then
				local isClear = true
				for _, one in obstacles do
					if covered(rect(x, y, size), one) > 0 then
						isClear = false
						break
					end
				end
				if isClear then
					best, least = { left = x, top = y }, move
				end
			end
		end
	end
	return best
end

-- By the pointer, down and to the right of it wherever that fits, and slid along to stay on the screen, under the chips
-- along the top. Near the bottom of the screen it slides up clear of the build bar, the tools and the notices, and near
-- the left edge it slides right clear of the cash, the bag and the menu, so that it never covers them. Where that would
-- put it over the pointer, as in the bottom right corner, it goes to the nearest side of the pointer with room instead:
-- there it would hide what the player points at, and take the mouse for its own. Only a small phone with a notice up can
-- have no such side; the spot says so then (`over`), and the mouse is taken to be on the card only at its buttons.
function CardSpot.pointer(hud: Hud, size: Point, point: Point): Spot
	local placed = hud.placed
	local edge = CardSpot.EDGE
	local topmost = placed.chips.top + placed.chips.height + edge
	local left = math.clamp(point.x + CardSpot.POINTER.x, edge, math.max(edge, hud.screen.x - edge - size.x))
	local top = math.clamp(point.y + CardSpot.POINTER.y, topmost, math.max(topmost, hud.screen.y - edge - size.y))
	local below: { Rect } = {}
	for _, one in { placed.bar, placed.tools, hud.picker } :: { Rect? } do
		if one then
			table.insert(below, one)
		end
	end
	-- Down the left: always right past them, so the card stays at the pointer's height. The menu slides away while
	-- building.
	local beside: { [Rect]: boolean } = {}
	for _, one in { placed.cash, placed.bag, if placed.bar then nil else placed.rail } :: { Rect? } do
		if one then
			table.insert(below, one)
			beside[one] = true
		end
	end
	for _, one in (hud.extra or {}) :: { Rect } do
		table.insert(below, one)
	end
	-- Down the right: the Core Quest and Rush cards, the guide's line under them, and the layer buttons. Left past them or
	-- down under them, whichever is the shorter way.
	local right: { Rect } = {}
	for _, one in { placed.order, placed.guide, placed.rush, placed.gauge } :: { Rect? } do
		if one then
			table.insert(right, one)
		end
	end
	local lowest = hud.screen.y - edge - size.y
	-- Up past one of them, or right past it where that is the shorter way, as past the tools down the left of a phone.
	-- Each slide can bring it onto another of them: a few passes settle it.
	local rightmost = hud.screen.x - edge - size.x
	for _ = 1, #below + #right + 1 do
		local moved = false
		for _, one in below do
			if covered(rect(left, top, size), one) > 0 then
				local lifted = math.max(topmost, one.top - edge - size.y)
				local pushed = one.right + edge
				local canPush = pushed <= rightmost and pushed > left
				if canPush and (beside[one] or lifted >= top or pushed - left < top - lifted) then
					left, moved = pushed, true
				elseif lifted < top then
					top, moved = lifted, true
				end
			end
		end
		for _, one in right do
			if covered(rect(left, top, size), one) > 0 then
				-- Only to a place clear of everything else, so it can't slide back onto the cash or the build bar.
				local function clear(x: number, y: number): boolean
					for _, other in below do
						if covered(rect(x, y, size), other) > 0 then
							return false
						end
					end
					for _, other in right do
						if covered(rect(x, y, size), other) > 0 then
							return false
						end
					end
					return true
				end
				local dropped = one.bottom + edge
				-- Left past it, down under it, or down under it and left of whatever stands beside it there.
				local wall = left
				for _, other in right do
					if other.top < dropped + size.y and other.bottom > dropped then
						wall = math.min(wall, other.left - edge - size.x)
					end
				end
				local best: { x: number, y: number }? = nil
				local bestMove = math.huge
				for _, spot in
					{ { x = one.left - edge - size.x, y = top }, { x = left, y = dropped }, { x = wall, y = dropped } }
				do
					local move = math.abs(spot.x - left) + math.abs(spot.y - top)
					if
						spot.x >= edge
						and spot.y <= lowest
						and move > 0
						and move < bestMove
						and clear(spot.x, spot.y)
					then
						best, bestMove = spot, move
					end
				end
				if best then
					left, top, moved = best.x, best.y, true
				elseif lowest > top and clear(left, lowest) then
					-- Nowhere clear of everything: as low as it goes, off the cards at least.
					top, moved = lowest, true
				end
			end
		end
		if not moved then
			break
		end
	end
	if isOver(rect(left, top, size), point, edge) then
		table.move(right, 1, #right, #below + 1, below)
		local spot = offPointer(hud, size, point, { x = left, y = top }, topmost, below)
		if spot then
			return spot
		end
	end
	return { left = left, top = top, over = isOver(rect(left, top, size), point, 0) }
end

-- Whether the pointer is on its way to a card with a button, so that the card waits for it: inside the box from where
-- the pointer was when it last pointed at what the card is about to the card's far corner.
function CardSpot.onTheWay(point: Point, from: Point, spot: Spot, size: Point): boolean
	local edge = CardSpot.EDGE
	local left = math.min(from.x, spot.left) - edge
	local top = math.min(from.y, spot.top) - edge
	local right = math.max(from.x, spot.left + size.x) + edge
	local bottom = math.max(from.y, spot.top + size.y) + edge
	return point.x >= left and point.x <= right and point.y >= top and point.y <= bottom
end

-- How far a point is from a card's nearest edge; none on it.
function CardSpot.away(point: Point, spot: Spot, size: Point): number
	local across = math.max(spot.left - point.x, point.x - spot.left - size.x, 0)
	local down = math.max(spot.top - point.y, point.y - spot.top - size.y, 0)
	return math.sqrt(across * across + down * down)
end

return CardSpot
