--!strict
-- Where a pointer goes for something out of view, such as the guide's arrow: on the left or right edge of the screen, or
-- along the top when it's above, and never along the bottom, where the hotbar and the build buttons are.
--
-- One rule for all of them. A pointer goes to the free place nearest to where it would rather be, on the side its thing
-- is on. At the left and right all of it stays in the outer quarter of the screen, and slides up or down past what is in
-- its way. Along the top it goes under or beside what is in its way, on its own half, and never comes down as far as the
-- character's head. Where nothing is free it isn't shown until there is a place; only the guide's arrow, at a side,
-- may go over the guide's own line first. There is one at each side at most, and two in all: who asks first is first.
--
-- It points the way to turn, never more than steeply up or down, so that it never reads as pointing at a button. Pure, so
-- that it can be tested.
--   local free = EdgeAim.clearOf(HudLayout.place(...), now, 18, 29)
--   local placed = EdgeAim.place({ x = 0, y = 1 }, free)
--   if placed then placed.x, placed.y, placed.turn, placed.side

local EdgeAim = {}

export type Edge = "left" | "right" | "top"

-- A pointer that has its place: its middle, half its size, and which edge it is at, if it isn't at a button instead.
export type Taken = { x: number, y: number, half: number, side: Edge? }

-- Where the guide's arrow last stood, in design pixels, and when: the other pointers go after it.
EdgeAim.guide = nil :: (Taken & { at: number })?

-- The steepest the arrow turns from flat on the left and right edges, in degrees.
EdgeAim.STEEPEST = 50
-- How much of the screen's width, at each side, a pointer at that side may be in.
EdgeAim.OUTER = 0.25
-- How far down the screen the character's head is: a pointer along the top never comes down to it.
EdgeAim.HEAD = 0.35
-- The most pointers at once.
EdgeAim.MOST = 2

-- The gap a pointer keeps from the HUD at a side, as shares of the whole of it: less where the whole of it doesn't fit.
local SQUEEZE = { 1, 0.75, 0.5, 0.25 }
-- How far a pointer at a side slides from half way down to stay at the very edge, as a share of the screen's height. Where
-- that isn't enough, it goes past a piece there, such as the menu's column, if that still is in the outer part.
local SLIDE = 1 / 6

export type Box = { left: number, top: number, right: number, bottom: number }

-- Something on the HUD, and whether this pointer may go over it.
export type Piece = Box & { soft: boolean }

type Span = { top: number, bottom: number }

-- Where a pointer may go, in one unit, such as design pixels.
export type Free = {
	pieces: { Piece },
	taken: { Taken },
	half: number,
	gap: number,
	-- The size of the screen, and how far the HUD keeps from its sides.
	width: number,
	height: number,
	margin: number,
	-- The foot of the chips along the top, and how far down a pointer reaches that points neither up nor down.
	chips: number,
	foot: number,
	-- Whether the chips stay left of the quest card, so that a pointer at the right needn't keep under them.
	card: boolean,
}

export type Placed = {
	-- Where the pointer's middle is, and which way it points in degrees: 0 is down, 90 is left.
	x: number,
	y: number,
	turn: number,
	side: Edge,
}

-- `angle` is in degrees from pointing right, clockwise on the screen, as atan2 gives with y down.
local function turnOf(angle: number): number
	return angle - 90
end

-- Whether a pointer with its middle there would come closer to something than it keeps.
local function touches(one: Box, x: number, y: number, keep: number): boolean
	return x > one.left - keep + 1e-6
		and x < one.right + keep - 1e-6
		and y > one.top - keep + 1e-6
		and y < one.bottom + keep - 1e-6
end

-- From where down to where a pointer that far across is clear of the HUD.
local function spansAt(free: Free, isLeft: boolean, x: number, keep: number, over: boolean): { Span }
	local blocked: { Span } = {}
	for _, one in free.pieces do
		if not (over and one.soft) and x > one.left - keep + 1e-6 and x < one.right + keep - 1e-6 then
			table.insert(blocked, { top = one.top - keep, bottom = one.bottom + keep })
		end
	end
	table.sort(blocked, function(a, b)
		return a.top < b.top
	end)
	local spans: { Span } = {}
	local from, foot = (if not isLeft and free.card then 0 else free.chips) + keep, free.height - keep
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

-- Where a pointer goes at the left or right that would rather be `wanted` down: at the very edge, or just past a piece
-- there (see SLIDE), a little closer to the HUD where there is little room.
local function atSide(free: Free, isLeft: boolean, wanted: number): (number?, number?)
	local middle = (free.chips + free.foot) / 2
	for _, over in { false, true } do
		for _, share in SQUEEZE do
			local keep = free.half + free.gap * share
			-- How far across it may be, from the edge inwards, as if everything were on the left.
			local columns = { free.margin + keep }
			for _, one in free.pieces do
				local x = (if isLeft then one.right else free.width - one.left) + keep
				if x > columns[1] and x + free.half <= free.width * EdgeAim.OUTER then
					table.insert(columns, x)
				end
			end
			table.sort(columns)
			local best: number?, spans: { Span }, shortest = nil, {}, math.huge
			for _, column in columns do
				local x = if isLeft then column else free.width - column
				local found = spansAt(free, isLeft, x, keep, over)
				-- By half way down and not by `wanted`, so that it doesn't jump in and out as the camera turns.
				local y = nearest(found, middle)
				if y and math.abs(y - middle) < shortest - 1e-6 then
					best, spans, shortest = x, found, math.abs(y - middle)
				end
				if shortest <= free.height * SLIDE then
					break
				end
			end
			if best then
				return best, nearest(spans, wanted)
			end
		end
	end
	return nil, nil
end

-- Where a pointer goes along the top that would rather be `wanted` across: up under the chips, or as little as it can
-- further down or along, on its own half of the screen.
local function atTop(free: Free, isLeft: boolean, wanted: number): (number?, number?)
	local keep, middle = free.half + free.gap, free.width / 2
	local top, edge = free.chips + keep, free.margin + keep
	local from, to = if isLeft then edge else middle, if isLeft then middle else free.width - edge
	wanted = math.clamp(wanted, from, to)
	local columns = { wanted }
	for _, one in free.pieces do
		table.insert(columns, one.left - keep)
		table.insert(columns, one.right + keep)
	end
	local lowest = math.max(free.height * EdgeAim.HEAD - free.half, top)
	local bestX: number?, bestY: number?, least = nil, nil, math.huge
	for _, x in columns do
		if x < from or x > to then
			continue
		end
		-- Down past each thing in its way: each moves it once at most.
		local y = top
		for _ = 1, #free.pieces do
			for _, one in free.pieces do
				if touches(one, x, y, keep) then
					y = one.bottom + keep
				end
			end
		end
		local far = math.abs(x - wanted) + (y - top)
		if y <= lowest and far < least - 1e-6 then
			bestX, bestY, least = x, y, far
		end
	end
	return bestX, bestY
end

-- `way` is which way the thing is from the middle of the screen, as seen on it: x to the right and y down. Nil when the
-- pointer isn't to be shown.
function EdgeAim.place(way: { x: number, y: number }, free: Free): Placed?
	local isLeft = way.x < 0
	-- Up, and more up than across: along the top.
	local isTop = way.y < 0 and math.abs(way.x) <= -way.y
	local side: Edge = if isTop then "top" elseif isLeft then "left" else "right"
	if #free.taken >= EdgeAim.MOST then
		return nil
	end
	for _, other in free.taken do
		if other.side == side then
			return nil
		end
	end
	local x: number?, y: number?
	local angle
	if isTop then
		x, y = atTop(free, isLeft, free.width / 2 + way.x / -way.y * (free.foot - free.chips) / 2)
		angle = math.deg(math.atan2(way.y, way.x))
	else
		-- How far down it goes for each pixel across. Straight up went along the top, so this is straight down.
		local slope = if math.abs(way.x) > 1e-6 then way.y / math.abs(way.x) else math.huge
		local wanted = if slope == math.huge
			then free.height
			else (free.chips + free.foot) / 2 + slope * (free.width / 2 - free.margin - free.half)
		x, y = atSide(free, isLeft, wanted)
		-- Down, or straight behind: down the side, pointing the way to turn.
		local steepest = math.rad(EdgeAim.STEEPEST)
		local tilt = math.deg(math.clamp(math.atan(slope), -steepest, steepest))
		angle = if isLeft then 180 - tilt else tilt
	end
	return if x and y then { x = x, y = y, turn = turnOf(angle), side = side } else nil
end

-- Where the middle of a pointer's label goes, `wide` by `tall`, `gap` from the pointer: on the inside of it, away from the
-- edge it is at, else over or under it, along that edge. Nil where it would lie over the HUD or a `notice`, or off the
-- screen: the pointer goes without it there.
function EdgeAim.label(
	placed: Placed,
	free: Free,
	wide: number,
	tall: number,
	gap: number,
	notice: Box?
): { x: number, y: number }?
	local out = free.half + gap
	local x, y = placed.x, placed.y
	local places
	if placed.side == "top" then
		places = { { x = x, y = y + out + tall / 2 } }
	else
		-- Its near end is where the pointer's is.
		local inwards = if placed.side == "left" then 1 else -1
		local along = x + inwards * (wide / 2 - free.half)
		places = {
			{ x = x + inwards * (out + wide / 2), y = y },
			{ x = along, y = y - out - tall / 2 },
			{ x = along, y = y + out + tall / 2 },
		}
	end
	for _, at in places do
		local isClear = at.x - wide / 2 >= free.margin
			and at.x + wide / 2 <= free.width - free.margin
			and at.y - tall / 2 >= free.chips
			and at.y + tall / 2 <= free.height
			and not (notice and EdgeAim.isOver(notice, at.x, at.y, wide, tall))
		for _, one in free.pieces do
			isClear = isClear and not EdgeAim.isOver(one, at.x, at.y, wide, tall)
		end
		if isClear then
			return at
		end
	end
	return nil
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

-- Whether something `wide` by `tall` about a point lies over a box.
function EdgeAim.isOver(box: Box, x: number, y: number, wide: number, tall: number): boolean
	return x + wide / 2 > box.left and x - wide / 2 < box.right and y + tall / 2 > box.top and y - tall / 2 < box.bottom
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
	-- The banner under the chips, while it is up.
	banner: Box?,
	-- How wide the guide's line is with the words it has, where that is known: HudLayout keeps room for its widest.
	guideWidth: number?,
	-- The buttons for building by touch, round the jump button, while building by touch.
	buttons: { left: number, top: number }?,
	-- What else is up now and then, such as a panel that is open.
	up: { Box? }?,
	-- The pointers that have their places already. Nil for the guide's arrow, which goes first.
	taken: { Taken }?,
}

-- Where a pointer may go. `half` is half the pointer's size, and `gap` is kept between it and the HUD.
function EdgeAim.clearOf(hud: Hud, now: Now, gap: number, half: number): Free
	local width, height = now.width, now.height
	local pieces: { Piece } = {}
	local function add(one: Box?, soft: boolean?)
		if one then
			table.insert(pieces, {
				left = one.left,
				top = one.top,
				right = one.right,
				bottom = one.bottom,
				soft = soft == true,
			})
		end
	end
	add(hud.cash)
	add(hud.bag)
	add(hud.gear)
	add(hud.gauge)
	add(hud.order)
	add(hud.rush)
	-- The menu, or while building the tools, in its place or in the corner, and the bar.
	if now.building then
		add(hud.tools)
		add(hud.bar)
	else
		add(hud.rail)
	end
	local line = hud.guide
	if line then
		local left = if now.guideWidth then math.max(line.left, line.right - now.guideWidth) else line.left
		-- The badges are drawn under it, and would be hidden.
		add({ left = left, top = line.top, right = line.right, bottom = line.bottom }, now.taken == nil)
	end
	add(now.banner)
	local up: { Box? } = now.up or {}
	for _, one in up do
		add(one)
	end
	local taken: { Taken } = now.taken or {}
	for _, one in taken do
		add({ left = one.x - one.half, top = one.y - one.half, right = one.x + one.half, bottom = one.y + one.half })
	end
	-- The bottom-right corner: the Build button, or the buttons for building by touch, with the jump button.
	local buttons = now.buttons
	add({
		left = math.min(if buttons then buttons.left else math.huge, width * (1 - EdgeAim.OUTER)),
		top = math.min(if buttons then buttons.top else math.huge, hud.lane.bottom),
		right = width,
		bottom = height,
	})
	return {
		pieces = pieces,
		taken = taken,
		half = half,
		gap = gap,
		width = width,
		height = height,
		margin = math.min(hud.cash.left, width - hud.gear.right),
		chips = math.max(hud.chips.top + hud.chips.height, now.chips or 0),
		foot = math.min(if now.building and hud.bar then hud.bar.top else hud.lane.bottom, height),
		card = hud.order ~= nil,
	}
end

return EdgeAim
