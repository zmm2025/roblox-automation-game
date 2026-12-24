--!strict
-- Where the guide's arrow goes for something out of view: on the left or right edge of the screen, or along the top
-- when it's above, and never along the bottom, where the hotbar and the build buttons are. It keeps inside a box clear
-- of the HUD, and points the way to turn, never more than steeply up or down, so that it never reads as pointing at a
-- button. Pure, so that it can be tested. In pixels.
--   local placed = EdgeAim.place({ width = 1280, height = 664, way = { x = 0, y = 1 }, box = { ... } })
--   placed.x, placed.y, placed.turn, placed.side

local EdgeAim = {}

-- Where the guide's arrow last stood on the edge of the screen, in pixels, and when: other pointers on the edge move
-- along it, off the arrow.
EdgeAim.guide = nil :: { x: number, y: number, at: number }?

-- The steepest the arrow turns from flat on the left and right edges, in degrees.
EdgeAim.STEEPEST = 50

export type Box = { left: number, top: number, right: number, bottom: number }

export type Point = { x: number, y: number }

export type Input = {
	width: number,
	height: number,
	-- Which way it is from the middle of the screen, as seen on it: x to the right and y down.
	way: { x: number, y: number },
	-- Where the arrow's point may go, kept clear of the HUD: from the left edge to `right`, the top to `bottom`.
	box: Box,
}

export type Placed = {
	-- Where the arrow points from, and which way it points in degrees: 0 is down, 90 is left.
	x: number,
	y: number,
	turn: number,
	side: "left" | "right" | "top",
}

-- `angle` is in degrees from pointing right, clockwise on the screen, as atan2 gives with y down.
local function turnOf(angle: number): number
	return angle - 90
end

function EdgeAim.place(input: Input): Placed
	local box = input.box
	local way = input.way
	local middleX, middleY = (box.left + box.right) / 2, (box.top + box.bottom) / 2
	-- Up, and more up than across: along the top.
	if way.y < 0 and math.abs(way.x) <= -way.y then
		local across = way.x / -way.y * (middleY - box.top)
		return {
			x = math.clamp(middleX + across, box.left, box.right),
			y = box.top,
			turn = turnOf(math.deg(math.atan2(way.y, way.x))),
			side = "top",
		}
	end
	local isLeft = way.x < 0
	-- Down, or straight behind: down the side, pointing the way to turn.
	-- How far down it goes for each pixel across. Straight up went along the top, so this is straight down.
	local slope = if math.abs(way.x) > 1e-6 then way.y / math.abs(way.x) else math.huge
	local half = (box.right - box.left) / 2
	local y = if slope == math.huge then box.bottom else middleY + slope * half
	local steepest = math.rad(EdgeAim.STEEPEST)
	local tilt = math.clamp(math.atan(slope), -steepest, steepest)
	local angle = if isLeft then 180 - math.deg(tilt) else math.deg(tilt)
	return {
		x = if isLeft then box.left else box.right,
		y = math.clamp(y, box.top, math.max(box.bottom, box.top)),
		turn = turnOf(angle),
		side = if isLeft then "left" else "right",
	}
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

-- Where a badge goes along its edge, `least` apart from the ones placed before it: on past them, or back before them
-- where on would put it over `panel`, a phone's panel of layers while that is open. `room` is how big the badge is with
-- the space it keeps round it.
function EdgeAim.apart(
	at: Point,
	taken: { Point },
	isAlongTop: boolean,
	least: number,
	room: number,
	panel: Box?
): Point
	local function past(step: number): Point
		local x, y = at.x, at.y
		for _, other in taken do
			if math.sqrt((other.x - x) ^ 2 + (other.y - y) ^ 2) < least then
				x = other.x + (if isAlongTop then step else 0)
				y = other.y + (if isAlongTop then 0 else step)
			end
		end
		return { x = x, y = y }
	end
	local on = past(least)
	return if panel and EdgeAim.isOver(panel, on.x, on.y, room, room) then past(-least) else on
end

-- The box that a pointer at the edge of the screen keeps its middle in, so that all of it stays clear of the HUD: in
-- from the menu or the tools on the left and the layer buttons on the right, under the cash and the cards at the top,
-- and over the Build button or the build bar at the bottom. `half` is half the pointer's size, and `panel` is a
-- phone's panel of layers while it is open. All in one unit, such as design pixels.
function EdgeAim.clearOf(
	placed: {
		cash: Box,
		bag: Box,
		rail: Box,
		gauge: Box,
		order: Box?,
		guide: Box?,
		rush: Box?,
		bar: Box?,
		tools: Box?,
		lane: { top: number, bottom: number, right: number },
	},
	size: { x: number, y: number },
	building: boolean,
	gap: number,
	half: number,
	panel: Box?
): Box
	local left = placed.cash.left
	local top = math.max(placed.cash.bottom, placed.bag.bottom)
	local right = placed.gauge.left
	local bottom = math.min(if building and placed.bar then placed.bar.top else placed.lane.bottom, size.y)
	-- The tools in the bottom-right corner, while building with a mouse.
	if building and placed.tools and placed.tools.left > placed.cash.right then
		bottom = math.min(bottom, placed.tools.top)
	end
	-- Each thing in a top corner keeps it under that thing where that leaves room to move up and down the edges, as on a
	-- monitor, and otherwise, as on a phone, in from its side: the menu or the tools on the left, and the cards on the
	-- right.
	local tools = placed.tools
	local leftSide = if not building
		then placed.rail
		elseif tools and tools.left <= placed.cash.right then tools
		else nil
	local function room(from: number): boolean
		return bottom - from - 2 * (gap + half) >= 4 * half
	end
	if leftSide then
		local column = leftSide.bottom - leftSide.top >= leftSide.right - leftSide.left
		if not column and room(math.max(top, leftSide.bottom)) then
			top = math.max(top, leftSide.bottom)
		else
			left = leftSide.right
		end
	end
	local under, beside = top, right
	for _, card in { placed.order, placed.guide, placed.rush, panel } :: { Box? } do
		if card then
			under = math.max(under, card.bottom)
			beside = math.min(beside, card.left)
		end
	end
	if room(under) then
		top = under
	else
		right = beside
	end
	left += gap + half
	right -= gap + half
	bottom -= gap + half
	top += gap + half
	return { left = left, top = top, right = math.max(right, left), bottom = math.max(bottom, top) }
end

return EdgeAim
