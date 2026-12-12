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
end)
