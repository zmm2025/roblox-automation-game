--!strict

local EdgeAim = require("../../../src/client/ui/EdgeAim")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- A 1280 by 664 screen: the cash and the bag top left with the menu under them, the quest card top right beside the
-- layer buttons, and one row of chips along the top.
local HUD: EdgeAim.Hud = {
	cash = { left = 14, top = 54, right = 344, bottom = 138 },
	bag = { left = 14, top = 142, right = 228, bottom = 182 },
	rail = { left = 14, top = 192, right = 86, bottom = 438 },
	gear = { left = 1218, top = 6, right = 1266, bottom = 54 },
	gauge = { left = 1198, top = 62, right = 1266, bottom = 554 },
	order = { left = 872, top = 6, right = 1188, bottom = 138 },
	guide = nil,
	rush = nil,
	bar = { left = 326, top = 540, right = 954, bottom = 654 },
	tools = { left = 1018, top = 512, right = 1266, bottom = 654 },
	lane = { top = 146, bottom = 554, right = 1188 },
	chips = { top = 6, height = 40 },
}
local GAP, HALF = 18, 29
local KEEP = GAP + HALF

local function freeWith(change: { [string]: any }?, more: { [string]: any }?): EdgeAim.Free
	local hud: any, now: any = table.clone(HUD), { width = 1280, height = 664, building = false }
	for key, value in change or {} :: { [string]: any } do
		hud[key] = value
	end
	for key, value in more or {} :: { [string]: any } do
		now[key] = value
	end
	return EdgeAim.clearOf(hud, now, GAP, HALF)
end

local FREE = freeWith()

local function towards(x: number, y: number, free: EdgeAim.Free?): EdgeAim.Placed
	local length = math.sqrt(x * x + y * y)
	return EdgeAim.place({ x = x / length, y = y / length }, free or FREE)
end

describe("EdgeAim.place", function()
	it("puts something straight below on a side edge, never along the bottom over the buttons", function()
		local placed = towards(0, 1)
		expect(placed.side == "left" or placed.side == "right").toBe(true)
		expect(placed.y <= HUD.lane.bottom - KEEP).toBe(true)
		-- Pointing the way to turn, not straight down at a button.
		expect(math.abs(placed.turn) < 90).toBe(true)
		expect(math.abs(placed.turn) >= 90 - EdgeAim.STEEPEST - 1e-6).toBe(true)
	end)

	it("goes on the side it is on", function()
		expect(towards(-1, 0).side).toBe("left")
		-- In from the menu.
		expect(towards(-1, 0).x).toBe(HUD.rail.right + KEEP)
		expect(towards(1, 0).side).toBe("right")
		-- In from the layer buttons, under the quest card.
		expect(towards(1, 0).x).toBe(HUD.gauge.left - KEEP)
		expect(towards(1, 0).y >= 138 + KEEP).toBe(true)
		expect(towards(-1, 2).side).toBe("left")
		expect(towards(1, 2).side).toBe("right")
	end)

	it("points left on the left and right on the right", function()
		-- 0 is down and 90 is left.
		expect(math.abs(towards(-1, 0).turn - 90) < 1e-6).toBe(true)
		expect(math.abs(towards(1, 0).turn + 90) < 1e-6).toBe(true)
	end)

	it("rides just under the row of chips in the middle, high over the character", function()
		local placed = towards(0, -1)
		expect(placed.side).toBe("top")
		expect(placed.x).toBe(640)
		expect(placed.y).toBe(6 + 40 + KEEP)
	end)

	it("keeps under a second row of chips, and under the banner while it is up", function()
		expect(towards(0, -1, freeWith(nil, { chips = 92 })).y).toBe(92 + KEEP)
		local banner = { left = 380, top = 58, right = 864, bottom = 122 }
		expect(towards(0, -1, freeWith(nil, { up = { banner } })).y).toBe(122 + KEEP)
	end)

	it("rides under the cash and the bag on the left, and beside the quest card on the right", function()
		-- A narrower screen, where the middle is near both.
		local free = freeWith({ order = { left = 560, top = 6, right = 876, bottom = 138 } }, { width = 900 })
		local left = towards(-1, -1.0001, free)
		expect(left.side).toBe("top")
		expect(left.x < HUD.bag.right + KEEP).toBe(true)
		expect(left.y).toBe(HUD.bag.bottom + KEEP)
		-- Right of the bag, only the cash is over it.
		local under = towards(-0.8, -1, free)
		expect(under.x > HUD.bag.right + KEEP and under.x < HUD.cash.right + KEEP).toBe(true)
		expect(under.y).toBe(HUD.cash.bottom + KEEP)
		local right = towards(1, -1.0001, free)
		expect(right.side).toBe("top")
		expect(right.x).toBe(560 - KEEP)
		expect(right.y).toBe(6 + 40 + KEEP)
	end)

	it("keeps clear of the guide's line as wide as it is, not as wide as it could be", function()
		local change = { guide = { left = 460, top = 134, right = 900, bottom = 168 } }
		-- Straight up, past the end of the line.
		expect(towards(0, -1, freeWith(change)).x).toBe(460 - KEEP)
		expect(towards(0, -1, freeWith(change, { guideWidth = 200 })).x).toBe(640)
	end)

	it("keeps out of the build tools in the corner, and the buttons for building by touch", function()
		local building = freeWith(nil, { building = true })
		expect(building.right.bottom <= (HUD.tools :: EdgeAim.Box).top - KEEP).toBe(true)
		-- No menu then: right out at the edge.
		expect(building.left.x).toBe(HUD.cash.left + KEEP)
		local touch = freeWith({ tools = HUD.rail }, { building = true, buttons = { left = 900, top = 330 } })
		expect(touch.right.bottom).toBe(330 - KEEP)
		expect(touch.left.x).toBe(HUD.rail.right + KEEP)
	end)

	it("slides down past what is in its way at the edge, and never goes in past the outer quarter", function()
		-- A menu in one row, as on a phone, as wide as a third of the screen.
		local row = freeWith({ rail = { left = 14, top = 192, right = 430, bottom = 340 } })
		expect(row.left.x).toBe(HUD.cash.left + KEEP)
		expect(towards(-1, 0, row).y).toBe(340 + KEEP)
	end)

	it("comes closer to the HUD where there is little room, and then goes over what matters least", function()
		-- From the foot of the cards to the buttons there is room for the badge, but not for all of its gap.
		local tight = freeWith({ lane = { top = 146, bottom = 138 + 2 * HALF + GAP, right = 1188 } })
		expect(tight.right.x > 1280 * 0.75 + HALF).toBe(true)
		expect(tight.right.top - HALF > 138 and tight.right.bottom + HALF < 138 + 2 * HALF + GAP).toBe(true)
		-- And here there is none: over the Rush card, not the quest card, the layer buttons or what is under them.
		local rush = { left = 930, top = 146, right = 1188, bottom = 250 }
		local none = freeWith({ rush = rush, lane = { top = 258, bottom = 258, right = 1188 } })
		local x, y = none.right.x, none.right.top
		expect(none.right.bottom).toBe(y)
		expect(x - HALF >= 1280 * 0.75 and x + HALF <= HUD.gauge.left).toBe(true)
		expect(y - HALF >= 138 and y + HALF <= 258).toBe(true)
	end)

	it("keeps clear of anything else that is up, such as a panel beside the layer buttons", function()
		local panel = { left = 960, top = 62, right = 1190, bottom = 330 }
		local free = freeWith({ order = nil }, { up = { panel } })
		for angle = 0, 359 do
			local at = towards(math.cos(math.rad(angle)), math.sin(math.rad(angle)), free)
			local isOver = at.x > panel.left - KEEP + 1e-6
				and at.x < panel.right + KEEP - 1e-6
				and at.y > panel.top - KEEP + 1e-6
				and at.y < panel.bottom + KEEP - 1e-6
			expect(isOver).toBe(false)
		end
		expect(towards(1, 0, free).x).toBe(HUD.gauge.left - KEEP)
		expect(towards(1, 0, free).y).toBe(330 + KEEP)
	end)

	it("points the same way wherever it has to go", function()
		for angle = 0, 350, 10 do
			local x, y = math.cos(math.rad(angle)), math.sin(math.rad(angle))
			local narrow = freeWith({ order = { left = 560, top = 6, right = 876, bottom = 138 } }, { chips = 92 })
			expect(math.abs(towards(x, y).turn - towards(x, y, narrow).turn) < 1e-6).toBe(true)
			expect(towards(x, y).side).toBe(towards(x, y, narrow).side)
		end
	end)

	it("points at something behind the camera along a side edge, at mid height, never low in the middle", function()
		local middle = { x = 640, y = 332 }
		-- Behind and below, a little to the left: its mirrored spot on the screen would be low and to the right.
		local way = EdgeAim.way({ x = -3, y = -20, z = 40 }, nil, middle)
		expect(way.x).toBe(-1)
		expect(way.y).toBe(0)
		local placed = EdgeAim.place(way, FREE)
		expect(placed.side).toBe("left")
		expect(placed.y).toBe((FREE.top + FREE.bottom) / 2)
		-- Straight behind goes to the right.
		expect(EdgeAim.way({ x = 0, y = 0, z = 10 }, nil, middle).x).toBe(1)
	end)

	it("points at something in front but off the screen from the middle towards it", function()
		local way = EdgeAim.way({ x = 50, y = 0, z = -10 }, { x = 1600, y = 332 }, { x = 640, y = 332 })
		expect(way.x).toBe(1)
		expect(way.y).toBe(0)
	end)
end)

describe("EdgeAim.clear", function()
	local APART = 76

	it("moves a pointer along its edge, off the one that is there, and leaves one that is clear alone", function()
		local placed = towards(1, 0)
		expect(EdgeAim.clear(placed, FREE, {}, APART)).toEqual({ x = placed.x, y = placed.y })
		local at = EdgeAim.clear(placed, FREE, { { x = placed.x, y = placed.y } }, APART)
		expect(at).toEqual({ x = placed.x, y = placed.y + APART })
	end)

	it("never moves one down onto the buttons, or off the HUD's free part", function()
		-- Little room on the right: from under a Rush card to over the Build button.
		local free = freeWith({
			order = { left = 872, top = 6, right = 1188, bottom = 280 },
			lane = { top = 146, bottom = 490, right = 1188 },
		})
		for y = free.right.top, free.right.bottom, 5 do
			local placed: EdgeAim.Placed = { x = free.right.x, y = y, turn = -90, side = "right" }
			local at = EdgeAim.clear(placed, free, { { x = placed.x, y = y } }, APART)
			expect(math.sqrt((at.x - placed.x) ^ 2 + (at.y - y) ^ 2) >= APART - 0.1).toBe(true)
			expect(at.x - HALF >= 1280 * 0.75).toBe(true)
			-- It may come a little closer than it would rather, but never onto one.
			local corner = { left = 960, top = 490, right = 1280, bottom = 664 }
			for _, one in { HUD.gauge, HUD.gear, corner, { left = 872, top = 6, right = 1188, bottom = 280 } } do
				local apartX = at.x <= one.left - HALF or at.x >= one.right + HALF
				local apartY = at.y <= one.top - HALF or at.y >= one.bottom + HALF
				expect(apartX or apartY).toBe(true)
			end
		end
	end)

	it("finds a place for a third", function()
		local placed = towards(-1, 0)
		local first = EdgeAim.clear(placed, FREE, {}, APART)
		local second = EdgeAim.clear(placed, FREE, { first }, APART)
		local third = EdgeAim.clear(placed, FREE, { first, second }, APART)
		for _, other in { first, second } do
			expect(math.sqrt((third.x - other.x) ^ 2 + (third.y - other.y) ^ 2) >= APART - 0.1).toBe(true)
		end
	end)
end)
