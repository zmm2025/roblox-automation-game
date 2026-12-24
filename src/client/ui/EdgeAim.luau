--!strict
-- Where a pointer goes for something out of view, such as the guide's arrow: on the left or right edge of the screen, or
-- along the top when it's above, and never along the bottom, where the hotbar and the build buttons are. It keeps clear
-- of every piece of the HUD that is really at its place: along the top it rides just under the row of chips in the middle
-- of the screen, under the cash and the bag on the left, and beside the quest cards on the right. At a side it stays in
-- the outer quarter of the screen, away from the character in the middle, and slides up or down past what is in its way.
-- It points the way to turn, never more than steeply up or down, so that it never reads as pointing at a button. Pure, so
-- that it can be tested.
--   local free = EdgeAim.clearOf(HudLayout.place(...), now, 18, 29)
--   local placed = EdgeAim.place({ x = 0, y = 1 }, free)
--   placed.x, placed.y, placed.turn, placed.side

local EdgeAim = {}

-- Where the guide's arrow last stood, at the edge of the screen or at a button, in design pixels, and when: the other
-- pointers move off it.
EdgeAim.guide = nil :: { x: number, y: number, at: number }?

-- The steepest the arrow turns from flat on the left and right edges, in degrees.
EdgeAim.STEEPEST = 50

-- How much of the screen's width, at each side, a pointer at that side may be in.
EdgeAim.OUTER = 0.25

-- How much each piece of the HUD matters: where there is no room for a pointer at a side, it goes over the one that
-- matters least. What is read counts for less than what is pressed. ANY is for a piece that isn't named here.
local MATTERS = {
	guide = 1,
	rush = 2,
	bag = 3,
	cash = 4,
	order = 5,
	rail = 6,
	gauge = 6,
	gear = 7,
	bar = 7,
	tools = 7,
}
local ANY, CORNER = 6, 7

-- The gap a pointer keeps from the HUD at a side, as shares of the whole of it: less where the whole of it doesn't fit.
local SQUEEZE = { 1, 0.75, 0.5, 0.25 }
-- How far a pointer at a side slides from half way down to stay at the very edge, as a share of the screen's height. Where
-- that isn't enough, it goes past a piece there, such as the menu's column, if that still is in the outer part.
local SLIDE = 1 / 6
-- The character stands in the middle third of the screen, with its head about this far down: a pointer along the top never
-- comes down to it there.
EdgeAim.HEAD = 0.35
-- How far apart the places are that it tries, where it has to look for one.
local STEP = 4

export type Box = { left: number, top: number, right: number, bottom: number }

-- Something on the HUD, and how much it matters.
export type Piece = Box & { matters: number }

-- Where the middle of a pointer may go on the left or right edge: how far across, from where down to where, and which
-- parts of that are free.
export type Side = { x: number, top: number, bottom: number, spans: { Span } }
export type Span = { top: number, bottom: number }

-- Where the middle of a pointer may go, so that all of it stays clear of the HUD. In one unit, such as design pixels.
export type Free = {
	left: Side,
	right: Side,
	-- Along the top it goes from the left side's edge to the right side's, as high as it can for where it is across:
	-- under or beside each of these.
	middle: number,
	top: number,
	bottom: number,
	under: { Box },
	beside: { Box },
	-- How far its middle keeps from each of them: half of it, and the gap.
	keep: number,
	half: number,
	gap: number,
	-- Everything on the HUD.
	pieces: { Piece },
	-- What a pointer at each side keeps under: the chips along the top, or the top of the screen on the right while the
	-- quest card is there, which the chips stay left of.
	roof: { left: number, right: number },
	-- The size of the screen, and how far the HUD keeps from its sides.
	width: number,
	height: number,
	margin: number,
}

-- Where another pointer's middle is.
export type Spot = { x: number, y: number }

export type Placed = {
	-- Where the pointer's middle is, and which way it points in degrees: 0 is down, 90 is left.
	x: number,
	y: number,
	turn: number,
	side: "left" | "right" | "top",
}

-- `angle` is in degrees from pointing right, clockwise on the screen, as atan2 gives with y down.
local function turnOf(angle: number): number
	return angle - 90
end

-- Whether a pointer with its middle there would touch something, or come closer to it than it keeps.
local function touches(one: Box, x: number, y: number, keep: number): boolean
	return x > one.left - keep and x < one.right + keep and y > one.top - keep and y < one.bottom + keep
end

-- Whether a pointer with its middle there would be on another one.
local function crowded(x: number, y: number, taken: { Spot }, apart: number): boolean
	for _, other in taken do
		if (x - other.x) ^ 2 + (y - other.y) ^ 2 < (apart - 0.01) ^ 2 then
			return true
		end
	end
	return false
end

-- The place in `spans` nearest to `y`.
local function nearest(spans: { Span }, y: number): number?
	local best: number? = nil
	for _, span in spans do
		local at = math.clamp(y, span.top, span.bottom)
		if best == nil or math.abs(at - y) <= math.abs(best - y) + 1e-6 then
			best = at
		end
	end
	return best
end

-- How far across a pointer may be at a side, from the edge inwards: at the edge, or just past something there, as long
-- as all of it stays in the outer part of the screen.
local function columns(free: Free, isLeft: boolean, keep: number): { number }
	-- As if everything were on the left.
	local first = free.margin + keep
	local found = { first }
	for _, one in free.pieces do
		local x = (if isLeft then one.right else free.width - one.left) + keep
		if x > first and x + free.half <= free.width * EdgeAim.OUTER and not table.find(found, x) then
			table.insert(found, x)
		end
	end
	table.sort(found)
	for index, x in found do
		found[index] = if isLeft then x else free.width - x
	end
	return found
end

-- From where down to where a pointer that far across is clear of the HUD, and of the other pointers.
local function spansAt(free: Free, isLeft: boolean, x: number, keep: number, taken: { Spot }, apart: number): { Span }
	local blocked: { Span } = {}
	for _, one in free.pieces do
		if x > one.left - keep + 1e-6 and x < one.right + keep - 1e-6 then
			table.insert(blocked, { top = one.top - keep, bottom = one.bottom + keep })
		end
	end
	for _, other in taken do
		local reach = apart * apart - (x - other.x) ^ 2
		if reach > 0 then
			table.insert(blocked, { top = other.y - math.sqrt(reach), bottom = other.y + math.sqrt(reach) })
		end
	end
	table.sort(blocked, function(a, b)
		return a.top < b.top
	end)
	local spans: { Span } = {}
	local from, foot = (if isLeft then free.roof.left else free.roof.right) + keep, free.height - keep
	for _, one in blocked do
		if math.min(one.top, foot) >= from then
			table.insert(spans, { top = from, bottom = math.min(one.top, foot) })
		end
		from = math.max(from, one.bottom)
	end
	if foot >= from then
		table.insert(spans, { top = from, bottom = foot })
	end
	return spans
end

local function sideOf(x: number, spans: { Span }): Side
	return { x = x, top = spans[1].top, bottom = spans[#spans].bottom, spans = spans }
end

-- Where a pointer may be at a side: at the very edge, or just past a piece there (see SLIDE). With no room at all it comes a little closer to the HUD than it would rather, and with none even then it
-- goes over the piece that matters least, nearest to `wanted`. It never leaves the outer part of the screen.
local function settle(free: Free, isLeft: boolean, wanted: number, taken: { Spot }, apart: number): Side
	local middle = (free.top + free.bottom) / 2
	for _, share in SQUEEZE do
		local keep = free.half + free.gap * share
		local found = columns(free, isLeft, keep)
		-- Which one is the same whether others have places there or not, so that it doesn't jump in and out.
		local first, shortest = 1, math.huge
		for index, x in found do
			local y = nearest(spansAt(free, isLeft, x, keep, {}, apart), middle)
			local away = if y then math.abs(y - middle) else math.huge
			if away < shortest - 1e-6 then
				first, shortest = index, away
			end
			if shortest <= free.height * SLIDE then
				break
			end
		end
		table.insert(found, 1, table.remove(found, first) :: number)
		for _, x in found do
			local spans = spansAt(free, isLeft, x, keep, taken, apart)
			if #spans > 0 then
				return sideOf(x, spans)
			end
		end
	end

	local half = free.half
	local found = columns(free, isLeft, free.keep)
	local best = { x = found[1], y = wanted, matters = math.huge, covers = math.huge }
	for _, x in found do
		for y = (if isLeft then free.roof.left else free.roof.right) + half, free.height - half, STEP do
			if crowded(x, y, taken, apart) then
				continue
			end
			local matters, covers = 0, 0
			for _, one in free.pieces do
				if touches(one, x, y, half) then
					matters = math.max(matters, one.matters)
					covers += (math.min(one.right, x + half) - math.max(one.left, x - half)) * (math.min(
						one.bottom,
						y + half
					) - math.max(one.top, y - half))
				end
			end
			local isBetter = matters < best.matters
				or matters == best.matters and covers < best.covers - 1e-6
				or matters == best.matters
					and covers <= best.covers + 1e-6
					and math.abs(y - wanted) < math.abs(best.y - wanted)
			if isBetter then
				best = { x = x, y = y, matters = matters, covers = covers }
			end
		end
	end
	return sideOf(best.x, { { top = best.y, bottom = best.y } })
end

-- Where along the top a pointer goes that would rather be `x` across: as high as it can there, under what is over it on
-- the left and in the middle, and beside what is there on the right.
local function along(free: Free, x: number): (number, number)
	local keep = free.keep
	local y = free.top
	x = math.clamp(x, math.min(free.left.x, free.right.x), math.max(free.left.x, free.right.x))
	-- Each thing moves it at most once each way, so this many looks are enough for it to settle.
	for _ = 1, 2 * (#free.under + #free.beside) + 1 do
		local moved = false
		for _, one in free.beside do
			if touches(one, x, y, keep) then
				x, y, moved = one.left - keep, free.top, true
			end
		end
		for _, one in free.under do
			if touches(one, x, y, keep) then
				moved = true
				local down = one.bottom + keep
				local isMiddle = math.abs(x - free.middle) < free.width / 6
				if down <= free.bottom and not (isMiddle and down + free.half > free.height * EdgeAim.HEAD) then
					y = down
				else
					-- No room under it: past it.
					x, y = one.right + keep, free.top
				end
			end
		end
		if not moved then
			break
		end
	end
	return x, y
end

-- `way` is which way the thing is from the middle of the screen, as seen on it: x to the right and y down.
function EdgeAim.place(way: { x: number, y: number }, free: Free): Placed
	-- Up, and more up than across: along the top.
	if way.y < 0 and math.abs(way.x) <= -way.y then
		local across = way.x / -way.y * (free.bottom - free.top) / 2
		local x, y = along(free, free.middle + across)
		return { x = x, y = y, turn = turnOf(math.deg(math.atan2(way.y, way.x))), side = "top" }
	end
	local isLeft = way.x < 0
	local side = if isLeft then free.left else free.right
	-- Down, or straight behind: down the side, pointing the way to turn.
	-- How far down it goes for each pixel across. Straight up went along the top, so this is straight down.
	local slope = if math.abs(way.x) > 1e-6 then way.y / math.abs(way.x) else math.huge
	local half = (free.right.x - free.left.x) / 2
	local y = if slope == math.huge then side.bottom else (free.top + free.bottom) / 2 + slope * half
	local steepest = math.rad(EdgeAim.STEEPEST)
	local tilt = math.clamp(math.atan(slope), -steepest, steepest)
	local angle = if isLeft then 180 - math.deg(tilt) else math.deg(tilt)
	return {
		x = side.x,
		y = nearest(side.spans, y) or side.top,
		turn = turnOf(angle),
		side = if isLeft then "left" else "right",
	}
end

-- Where a pointer goes when others have places already: along its edge, `apart` from each of them, to the nearest place
-- that keeps clear of the HUD too.
function EdgeAim.clear(placed: Placed, free: Free, taken: { Spot }, apart: number): Spot
	if not crowded(placed.x, placed.y, taken, apart) then
		return { x = placed.x, y = placed.y }
	end
	if placed.side == "top" then
		for away = STEP, free.width, STEP do
			for _, across in { placed.x + away, placed.x - away } do
				local x, y = along(free, across)
				local fits = y <= free.bottom and not crowded(x, y, taken, apart)
				for _, one in free.pieces do
					fits = fits and not touches(one, x, y, free.keep)
				end
				if fits then
					return { x = x, y = y }
				end
			end
		end
	end
	local isLeft = if placed.side == "top" then placed.x < free.middle else placed.side == "left"
	local side = settle(free, isLeft, placed.y, taken, apart)
	return { x = side.x, y = nearest(side.spans, placed.y) or placed.y }
end

-- Which way something out of view is, as seen on the screen, from where it is in the camera's space (x right, y up, z
-- behind) and, when it is in front, where it lands on the screen and the screen's middle, in pixels. Something behind
-- the camera is pointed at along the left or right edge, the way to turn, and never along the bottom: its spot on the
-- screen is mirrored there and would say the wrong thing. A unit vector, x right and y down.
function EdgeAim.way(
	relative: { x: number, y: number, z: number },
	screen: { x: number, y: number }?,
	middle: { x: number, y: number }
): { x: number, y: number }
	local x, y
	if relative.z > 0 then
		-- Behind: turn towards its side, or to the right when it is straight behind.
		x, y = if relative.x < -1e-3 then -1 else 1, 0
	elseif screen then
		x, y = screen.x - middle.x, screen.y - middle.y
	else
		x, y = relative.x, -relative.y
	end
	local length = math.sqrt(x * x + y * y)
	if length < 1e-6 then
		return { x = 0, y = 1 }
	end
	return { x = x / length, y = y / length }
end

-- What HudLayout says of where the HUD is: a HudLayout.Placed.
export type Hud = {
	cash: Box,
	bag: Box,
	rail: Box,
	gear: Box,
	gauge: Box,
	order: Box?,
	guide: Box?,
	pointer: Box?,
	rush: Box?,
	bar: Box?,
	tools: Box?,
	lane: { top: number, bottom: number, right: number },
	chips: { top: number, height: number },
}

-- What it doesn't say.
export type Now = {
	-- How tall the screen is, and how wide.
	width: number,
	height: number,
	building: boolean,
	-- How far down the row of chips along the top reaches, where that is further than one row.
	chips: number?,
	-- How wide the guide's line is with the words it has, where that is known: HudLayout keeps room for its widest.
	guideWidth: number?,
	-- The buttons for building by touch, round the jump button, while building by touch.
	buttons: { left: number, top: number }?,
	-- What is only up now and then, such as the banner under the chips.
	up: { Box? }?,
}

-- Where a pointer may go to stay clear of all of the HUD. `half` is half the pointer's size, and `gap` is kept between
-- them. All in one unit, such as design pixels.
function EdgeAim.clearOf(hud: Hud, now: Now, gap: number, half: number): Free
	local keep = gap + half
	local width, height = now.width, now.height
	local chips = math.max(hud.chips.top + hud.chips.height, now.chips or 0)
	local pieces: { Piece } = {}
	local under: { Box }, beside: { Box } = {}, {}
	-- Along the top a pointer goes under what is on the left or in the middle, and beside what is on the right.
	local function add(one: Box?, matters: number, isUnder: boolean?)
		if one == nil then
			return
		end
		table.insert(pieces, {
			left = one.left,
			top = one.top,
			right = one.right,
			bottom = one.bottom,
			matters = matters,
		})
		local goesUnder = if isUnder ~= nil then isUnder else one.left < width / 2
		table.insert(if goesUnder then under else beside, one)
	end

	local line = hud.guide
	if line and now.guideWidth then
		line = {
			left = math.max(line.left, line.right - now.guideWidth),
			top = line.top,
			right = line.right,
			bottom = line.bottom,
		}
	end
	add(hud.cash, MATTERS.cash)
	add(hud.bag, MATTERS.bag)
	-- The menu, or while building the tools, in its place or in the corner, and the bar.
	if now.building then
		add(hud.tools, MATTERS.tools)
		add(hud.bar, MATTERS.bar)
	else
		add(hud.rail, MATTERS.rail)
	end
	add(hud.order, MATTERS.order, false)
	add(line, MATTERS.guide, false)
	add(hud.rush, MATTERS.rush, false)
	add(hud.gear, MATTERS.gear)
	add(hud.gauge, MATTERS.gauge)
	-- The guide's arrow at the card while it rings it.
	add(hud.pointer, CORNER, false)
	local up: { Box? } = now.up or {}
	for _, one in up do
		add(one, ANY)
	end
	-- The bottom-right corner: the Build button, or the buttons for building by touch, with the jump button.
	local buttons = now.buttons
	add({
		left = math.min(if buttons then buttons.left else math.huge, width * (1 - EdgeAim.OUTER)),
		top = math.min(if buttons then buttons.top else math.huge, hud.lane.bottom),
		right = width,
		bottom = height,
	}, CORNER)

	local top = chips + keep
	local foot = if now.building and hud.bar then hud.bar.top else hud.lane.bottom
	local nowhere: Side = { x = 0, top = 0, bottom = 0, spans = {} }
	local free: Free = {
		left = nowhere,
		right = nowhere,
		middle = width / 2,
		top = top,
		bottom = math.max(math.min(foot, height) - keep, top),
		under = under,
		beside = beside,
		keep = keep,
		half = half,
		gap = gap,
		pieces = pieces,
		roof = { left = chips, right = if hud.order then hud.order.top else chips },
		width = width,
		height = height,
		margin = math.min(hud.cash.left, width - hud.gear.right),
	}
	local middle = (free.top + free.bottom) / 2
	free.left = settle(free, true, middle, {}, 0)
	free.right = settle(free, false, middle, {}, 0)
	return free
end

return EdgeAim
