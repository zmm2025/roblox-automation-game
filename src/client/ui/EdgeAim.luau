--!strict
-- Where the guide's arrow goes for something out of view: on the left or right edge of the screen, or along the top
-- when it's above, and never along the bottom, where the hotbar and the build buttons are. It keeps inside a box clear
-- of the HUD, and points the way to turn, never more than steeply up or down, so that it never reads as pointing at a
-- button. Pure, so that it can be tested. In pixels.
--   local placed = EdgeAim.place({ width = 1280, height = 664, way = { x = 0, y = 1 }, box = { ... } })
--   placed.x, placed.y, placed.turn, placed.side

local EdgeAim = {}

-- The steepest the arrow turns from flat on the left and right edges, in degrees.
EdgeAim.STEEPEST = 50

export type Box = { left: number, top: number, right: number, bottom: number }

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

return EdgeAim
