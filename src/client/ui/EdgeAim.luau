--!strict
-- Where a pointer goes for something out of view, such as the guide's arrow: on the left or right edge of the screen, or
-- along the top when it's above, and never along the bottom, where the hotbar and the build buttons are. It keeps clear
-- of the HUD that is really at its place: along the top it rides just under the row of chips in the middle of the
-- screen, under the cash and the bag on the left, and beside the quest cards on the right. It points the way to turn,
-- never more than steeply up or down, so that it never reads as pointing at a button. Pure, so that it can be tested.
--   local free = EdgeAim.clearOf(HudLayout.place(...), now, 18, 29)
--   local placed = EdgeAim.place({ x = 0, y = 1 }, free)
--   placed.x, placed.y, placed.turn, placed.side

local EdgeAim = {}

-- Where the guide's arrow last stood on the edge of the screen, in design pixels, and when: other pointers on the edge move
-- along it, off the arrow.
EdgeAim.guide = nil :: { x: number, y: number, at: number }?

-- The steepest the arrow turns from flat on the left and right edges, in degrees.
EdgeAim.STEEPEST = 50

export type Box = { left: number, top: number, right: number, bottom: number }

-- Where the middle of a pointer may go on the left or right edge: how far across, and from where down to where.
export type Side = { x: number, top: number, bottom: number }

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
}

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
				if one.bottom + keep <= free.bottom then
					y = one.bottom + keep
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
	local y = if slope == math.huge then side.bottom else (side.top + side.bottom) / 2 + slope * half
	local steepest = math.rad(EdgeAim.STEEPEST)
	local tilt = math.clamp(math.atan(slope), -steepest, steepest)
	local angle = if isLeft then 180 - math.deg(tilt) else math.deg(tilt)
	return {
		x = side.x,
		y = math.clamp(y, side.top, math.max(side.bottom, side.top)),
		turn = turnOf(angle),
		side = if isLeft then "left" else "right",
	}
end

-- Where a pointer goes when others have places on the edge already: `apart` along the edge from the one it would sit
-- on, down or right of it if it still keeps clear of the HUD there, or else up or left of it, or else in from the edge.
function EdgeAim.clear(
	placed: Placed,
	free: Free,
	taken: { { x: number, y: number } },
	apart: number
): { x: number, y: number }
	local function crowded(x: number, y: number): { x: number, y: number }?
		for _, other in taken do
			local dx, dy = x - other.x, y - other.y
			if dx * dx + dy * dy < (apart - 0.01) ^ 2 then
				return other
			end
		end
		return nil
	end
	local other = crowded(placed.x, placed.y)
	if other == nil then
		return { x = placed.x, y = placed.y }
	end
	local isTop = placed.side == "top"
	local side = if placed.side == "left" then free.left else free.right
	local inward = if placed.side == "left" then 1 else -1
	local spots: { { number } } = if isTop
		then { { 1, 0 }, { -1, 0 }, { 0, 1 } }
		else { { 0, 1 }, { 0, -1 }, { inward, 0 }, { 2 * inward, 0 } }
	for _, spot in spots do
		local x, y = other.x + spot[1] * apart, other.y + spot[2] * apart
		local fits = if isTop
			then x >= free.left.x and x <= free.right.x and y <= free.bottom
			else y >= side.top and y <= side.bottom
		for _, list in { free.under, free.beside } do
			for _, one in list do
				fits = fits and not touches(one, x, y, free.keep)
			end
		end
		if fits and crowded(x, y) == nil then
			return { x = x, y = y }
		end
	end
	-- Nowhere is clear of everything: better on the other pointer than on a button.
	return { x = placed.x, y = placed.y }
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
}

-- Where a pointer may go to stay clear of all of the HUD. `half` is half the pointer's size, and `gap` is kept between
-- them. All in one unit, such as design pixels.
function EdgeAim.clearOf(hud: Hud, now: Now, gap: number, half: number): Free
	local keep = gap + half
	local top = math.max(hud.chips.top + hud.chips.height, now.chips or 0) + keep
	local foot = if now.building and hud.bar then hud.bar.top else hud.lane.bottom
	local bottom = math.min(foot, now.height) - keep
	local tools = if now.building then hud.tools else nil
	local inCorner = tools ~= nil and tools.left > hud.cash.right
	-- The menu, or the build tools in its place.
	local leftSide = if not now.building then hud.rail elseif inCorner then nil else tools
	-- The build tools in the bottom-right corner, or the buttons for building by touch there.
	local corner: { left: number, top: number }? = if inCorner then tools :: any else now.buttons
	local cards: { Box } = {}
	local line = hud.guide
	if line and now.guideWidth then
		line = {
			left = math.max(line.left, line.right - now.guideWidth),
			top = line.top,
			right = line.right,
			bottom = line.bottom,
		}
	end
	for _, card in { hud.order, line, hud.rush } :: { Box? } do
		if card then
			table.insert(cards, card)
		end
	end

	-- The left: under the cash and the bag, and in from the menu, or under it where it is a row with room under it.
	local left: Side =
		{ x = hud.cash.left + keep, top = math.max(hud.cash.bottom, hud.bag.bottom) + keep, bottom = bottom }
	local under = { hud.cash, hud.bag }
	if leftSide then
		table.insert(under, leftSide)
		local column = leftSide.bottom - leftSide.top >= leftSide.right - leftSide.left
		if not column and leftSide.bottom + keep <= bottom then
			left.top = math.max(left.top, leftSide.bottom + keep)
		else
			left.x = leftSide.right + keep
		end
	end
	if now.banner then
		table.insert(under, now.banner)
	end

	-- The right: in from the layer buttons, and under the cards wherever it fits between them and the foot, and
	-- otherwise beside them. It goes over what is in the corner below where that leaves room to move, or beside it.
	local right: Side = { x = hud.gauge.left - keep, top = top, bottom = bottom }
	if corner then
		if corner.top - keep - right.top >= 4 * half then
			right.bottom = math.min(right.bottom, corner.top - keep)
		else
			right.x = math.min(right.x, corner.left - keep)
		end
	end
	local below, beside = right.top, right.x
	for _, card in cards do
		below = math.max(below, card.bottom + keep)
		beside = math.min(beside, card.left - keep)
	end
	if below <= right.bottom then
		right.top = below
	else
		right.x = beside
	end
	left.bottom = math.max(left.bottom, left.top)
	right.bottom = math.max(right.bottom, right.top)
	right.x = math.max(right.x, left.x)

	table.insert(cards, hud.gear)
	table.insert(cards, hud.gauge)
	return {
		left = left,
		right = right,
		middle = now.width / 2,
		top = top,
		bottom = math.max(bottom, top),
		under = under,
		beside = cards,
		keep = keep,
	}
end

return EdgeAim
