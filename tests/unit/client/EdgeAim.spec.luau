--!strict

local EdgeAim = require("../../../src/client/ui/EdgeAim")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- A 1280 by 664 screen, with the box clear of the HUD: the hotbar and build buttons below 400.
local BOX = { left = 170, top = 190, right = 1110, bottom = 400 }

local function place(x: number, y: number): EdgeAim.Placed
	local length = math.sqrt(x * x + y * y)
	return EdgeAim.place({ width = 1280, height = 664, way = { x = x / length, y = y / length }, box = BOX })
end

local function inBox(placed: EdgeAim.Placed): boolean
	return placed.x >= BOX.left and placed.x <= BOX.right and placed.y >= BOX.top and placed.y <= BOX.bottom
end

describe("EdgeAim.place", function()
	it("puts something straight below on a side edge, never along the bottom over the buttons", function()
		local placed = place(0, 1)
		expect(placed.side == "left" or placed.side == "right").toBe(true)
		expect(placed.y <= BOX.bottom).toBe(true)
		expect(inBox(placed)).toBe(true)
		-- Pointing the way to turn, not straight down at a button.
		expect(math.abs(placed.turn) < 90).toBe(true)
		expect(math.abs(placed.turn) >= 90 - EdgeAim.STEEPEST - 1e-6).toBe(true)
	end)

	it("goes on the side it is on", function()
		expect(place(-1, 0).side).toBe("left")
		expect(place(-1, 0).x).toBe(BOX.left)
		expect(place(1, 0).side).toBe("right")
		expect(place(1, 0).x).toBe(BOX.right)
		expect(place(-1, 2).side).toBe("left")
		expect(place(1, 2).side).toBe("right")
	end)

	it("points left on the left and right on the right", function()
		-- 0 is down and 90 is left.
		expect(math.abs(place(-1, 0).turn - 90) < 1e-6).toBe(true)
		expect(math.abs(place(1, 0).turn + 90) < 1e-6).toBe(true)
	end)

	it("goes along the top for something above", function()
		local placed = place(0.2, -1)
		expect(placed.side).toBe("top")
		expect(placed.y).toBe(BOX.top)
		expect(inBox(placed)).toBe(true)
	end)

	it("always stays in the box", function()
		for angle = 0, 350, 10 do
			local way = { x = math.cos(math.rad(angle)), y = math.sin(math.rad(angle)) }
			local placed = EdgeAim.place({ width = 1280, height = 664, way = way, box = BOX })
			expect(inBox(placed)).toBe(true)
			expect(placed.side ~= "bottom" :: any).toBe(true)
		end
	end)

	it("points at something behind the camera along a side edge, at mid height, never low in the middle", function()
		local middle = { x = 640, y = 332 }
		-- Behind and below, a little to the left: its mirrored spot on the screen would be low and to the right.
		local way = EdgeAim.way({ x = -3, y = -20, z = 40 }, nil, middle)
		expect(way.x).toBe(-1)
		expect(way.y).toBe(0)
		local placed = EdgeAim.place({
			width = 1280,
			height = 664,
			way = way,
			box = { left = 120, top = 150, right = 1160, bottom = 540 },
		})
		expect(placed.side).toBe("left")
		expect(placed.x).toBe(120)
		expect(placed.y).toBe((150 + 540) / 2)
		-- Straight behind goes to the right.
		expect(EdgeAim.way({ x = 0, y = 0, z = 10 }, nil, middle).x).toBe(1)
	end)

	it("points at something in front but off the screen from the middle towards it", function()
		local way = EdgeAim.way({ x = 50, y = 0, z = -10 }, { x = 1600, y = 332 }, { x = 640, y = 332 })
		expect(way.x).toBe(1)
		expect(way.y).toBe(0)
	end)
end)

describe("EdgeAim.apart", function()
	local panel = { left = 400, top = 50, right = 600, bottom = 160 }

	it("leaves a badge with nothing near it where it is", function()
		expect(EdgeAim.apart({ x = 300, y = 100 }, { { x = 100, y = 100 } }, true, 76, 76, panel)).toEqual({
			x = 300,
			y = 100,
		})
	end)

	it("moves one along its edge past the ones before it", function()
		local taken = { { x = 300, y = 100 }, { x = 376, y = 100 } }
		expect(EdgeAim.apart({ x = 310, y = 100 }, taken, true, 76, 76, nil)).toEqual({ x = 452, y = 100 })
		expect(EdgeAim.apart({ x = 300, y = 110 }, taken, false, 76, 76, nil)).toEqual({ x = 300, y = 176 })
	end)

	it("goes back before them rather than over the open panel of layers", function()
		local at = EdgeAim.apart({ x = 350, y = 100 }, { { x = 350, y = 100 } }, true, 76, 76, panel)
		expect(at).toEqual({ x = 274, y = 100 })
		expect(EdgeAim.isOver(panel, at.x, at.y, 76, 76)).toBe(false)
	end)
end)

describe("EdgeAim.isOver", function()
	local box = { left = 100, top = 100, right = 200, bottom = 150 }

	it("is so for any part of it, and not for one just beside it", function()
		expect(EdgeAim.isOver(box, 150, 125, 10, 10)).toBe(true)
		expect(EdgeAim.isOver(box, 91, 91, 20, 20)).toBe(true)
		expect(EdgeAim.isOver(box, 90, 125, 20, 20)).toBe(false)
		expect(EdgeAim.isOver(box, 150, 160, 20, 20)).toBe(false)
	end)
end)
