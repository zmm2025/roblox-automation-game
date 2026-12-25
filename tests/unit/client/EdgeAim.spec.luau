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
	return EdgeAim.place({ x = x / length, y = y / length }, free or FREE) :: EdgeAim.Placed
end

describe("EdgeAim.place", function()
	it("puts something straight below on a side edge, never along the bottom over the buttons", function()
		local placed = towards(0, 1)
		expect(placed.side).toBe("right")
		expect(placed.y <= HUD.lane.bottom - KEEP).toBe(true)
		-- Pointing the way to turn, not straight down at a button.
		expect(math.abs(placed.turn) < 90).toBe(true)
		expect(math.abs(placed.turn) >= 90 - EdgeAim.STEEPEST - 1e-6).toBe(true)
	end)

	it("goes on the side it is on, and points that way", function()
		-- 0 is down and 90 is left. In from the menu, and from the layer buttons.
		local left, right = towards(-1, 0), towards(1, 0)
		expect(left.side).toBe("left")
		expect(left.x).toBe(HUD.rail.right + KEEP)
		expect(left.turn).toBeCloseTo(90, 1e-6)
		expect(right.side).toBe("right")
		expect(right.x).toBe(HUD.gauge.left - KEEP)
		expect(right.turn).toBeCloseTo(-90, 1e-6)
		expect(towards(-1, 2).side).toBe("left")
		expect(towards(1, 2).side).toBe("right")
	end)

	it("rides just under the chips in the middle, under all their rows and the banner", function()
		local placed = towards(0, -1)
		expect(placed.side).toBe("top")
		expect(placed.x).toBe(640)
		expect(placed.y).toBe(6 + 40 + KEEP)
		expect(towards(0, -1, freeWith(nil, { chips = 92 })).y).toBe(92 + KEEP)
		local banner = { left = 380, top = 58, right = 864, bottom = 122 }
		expect(towards(0, -1, freeWith(nil, { banner = banner })).y).toBe(122 + KEEP)
		-- On a low screen that would be down at the character's head: it waits until the banner has gone.
		expect(EdgeAim.place({ x = 0, y = -1 }, freeWith(nil, { height = 400, banner = banner }))).toBe(nil)
	end)

	it("stays on its own half along the top, whatever is in its way there", function()
		-- Only just past the middle, with something there whose near end is on the other half.
		local up = { left = 630, top = 40, right = 860, bottom = 130 }
		local free = freeWith(nil, { up = { up } })
		expect(towards(0.01, -1, free).x >= 640).toBe(true)
		expect(towards(-0.01, -1, free).x <= 640).toBe(true)
	end)

	it("keeps clear of the guide's line as wide as it is, not as wide as it could be", function()
		local change = { guide = { left = 460, top = 60, right = 900, bottom = 100 } }
		expect(towards(0, -1, freeWith(change)).y).toBe(100 + KEEP)
		expect(towards(0, -1, freeWith(change, { guideWidth = 200 })).y).toBe(6 + 40 + KEEP)
	end)

	it("slides down past what is in its way at a side, and never goes in past the outer quarter", function()
		-- A menu in one row, as on a phone, as wide as a third of the screen.
		local row = freeWith({ rail = { left = 14, top = 192, right = 430, bottom = 340 } })
		expect(towards(-1, 0, row).x).toBe(HUD.cash.left + KEEP)
		expect(towards(-1, 0, row).y).toBe(340 + KEEP)
	end)

	it(
		"comes closer to the HUD where there is little room, only the guide's over its own line, and then isn't shown",
		function()
			-- From the foot of the card to the buttons there is room for the badge, but not for all of its gap.
			local foot = 138 + 2 * HALF + GAP
			local tight = towards(1, 0, freeWith({ lane = { top = 146, bottom = foot, right = 1188 } }))
			expect(tight.x - HALF > 1280 * 0.75).toBe(true)
			expect(tight.y - HALF > 138 and tight.y + HALF < foot).toBe(true)
			local line = { left = 960, top = 138, right = 1188, bottom = 172 }
			local over = towards(1, 0, freeWith({ guide = line, lane = { top = 146, bottom = foot, right = 1188 } }))
			expect(over.y).toBe(tight.y)
			-- A badge would be hidden behind the line.
			local badge = freeWith(
				{ guide = line, lane = { top = 146, bottom = foot, right = 1188 } },
				{ taken = {} :: { EdgeAim.Taken } }
			)
			expect(EdgeAim.place({ x = 1, y = 0 }, badge)).toBe(nil)
			expect(EdgeAim.place({ x = 1, y = 0 }, freeWith({ lane = { top = 146, bottom = 190, right = 1188 } }))).toBe(
				nil
			)
		end
	)

	it("keeps clear of anything else that is up, such as a panel beside the layer buttons", function()
		local panel = { left = 960, top = 62, right = 1190, bottom = 360 }
		local free = freeWith({ order = nil }, { up = { panel } })
		expect(towards(1, 0, free).x).toBe(HUD.gauge.left - KEEP)
		expect(towards(1, 0, free).y).toBe(360 + KEEP)
	end)

	it("keeps clear of the card about the part in hand in Build mode, and still shows", function()
		local card = { left = 14, top = 330, right = 330, bottom = 530 }
		local building = freeWith({ rail = nil }, { building = true, up = { card } })
		for _, down in { 0, 0.5, 1 } do
			local placed = towards(-1, down, building)
			expect(placed.side).toBe("left")
			local isBeside = placed.x - HALF > card.right
			expect(isBeside or placed.y + HALF < card.top or placed.y - HALF > card.bottom).toBe(true)
		end
	end)

	it("shows one at each side, and two in all, each off the others", function()
		local first: EdgeAim.Taken = { x = towards(1, 0).x, y = towards(1, 0).y, half = 38, side = "right" }
		local free = freeWith(nil, { taken = { first } })
		expect(EdgeAim.place({ x = 1, y = 0 }, free)).toBe(nil)
		expect(towards(-1, 0, free).side).toBe("left")
		local two = freeWith(nil, { taken = { first, { x = 640, y = 90, half = 29, side = "top" } :: EdgeAim.Taken } })
		expect(EdgeAim.place({ x = -1, y = 0 }, two)).toBe(nil)
		-- One at a button is at no side: the next goes beside it.
		local button: EdgeAim.Taken = { x = first.x, y = first.y, half = 38 }
		local beside = towards(1, 0, freeWith(nil, { taken = { button } }))
		expect(beside.side).toBe("right")
		expect(math.abs(beside.y - button.y) >= 38 + HALF).toBe(true)
	end)

	it("points at something behind the camera along a side edge, at mid height, never low in the middle", function()
		local middle = { x = 640, y = 332 }
		-- Behind and below, a little to the left: its mirrored spot on the screen would be low and to the right.
		local way = EdgeAim.way({ x = -3, y = -20, z = 40 }, nil, middle)
		expect(way.x).toBe(-1)
		expect(way.y).toBe(0)
		local placed = EdgeAim.place(way, FREE) :: EdgeAim.Placed
		expect(placed.side).toBe("left")
		expect(placed.y).toBe((46 + HUD.lane.bottom) / 2)
		-- Straight behind goes to the right.
		expect(EdgeAim.way({ x = 0, y = 0, z = 10 }, nil, middle).x).toBe(1)
	end)

	it("points at something in front but off the screen from the middle towards it", function()
		local way = EdgeAim.way({ x = 50, y = 0, z = -10 }, { x = 1600, y = 332 }, { x = 640, y = 332 })
		expect(way.x).toBe(1)
		expect(way.y).toBe(0)
	end)
end)

describe("EdgeAim.label", function()
	local WIDE, TALL = 160, 28

	it("goes on the inside of the pointer, and under the one along the top", function()
		local left, right, top = towards(-1, 0), towards(1, 0), towards(0, -1)
		expect(EdgeAim.label(left, FREE, WIDE, TALL, 12)).toEqual({ x = left.x + HALF + 12 + WIDE / 2, y = left.y })
		expect(EdgeAim.label(right, FREE, WIDE, TALL, 12)).toEqual({ x = right.x - HALF - 12 - WIDE / 2, y = right.y })
		expect(EdgeAim.label(top, FREE, WIDE, TALL, 12)).toEqual({ x = top.x, y = top.y + HALF + 12 + TALL / 2 })
	end)

	it("goes over or under it where something is beside it, and nowhere where there is no room", function()
		local left = towards(-1, 0)
		-- A part's card and the build bar's first slot to the right of the pointer.
		local beside = { left = left.x + HALF + 4, top = left.y - 20, right = 700, bottom = left.y + 20 }
		local free = freeWith(nil, { up = { beside } })
		local at = EdgeAim.label(left, free, WIDE, TALL, 12) :: any
		expect(at.y).toBe(left.y - HALF - 12 - TALL / 2)
		expect(at.x - WIDE / 2).toBe(left.x - HALF)
		-- A notice there: under it.
		local notice = { left = 90, top = left.y - 120, right = 500, bottom = left.y - HALF - 4 }
		expect((EdgeAim.label(left, free, WIDE, TALL, 12, notice) :: any).y).toBe(left.y + HALF + 12 + TALL / 2)
		local all = { left = 90, top = left.y - 120, right = 500, bottom = left.y + 120 }
		expect(EdgeAim.label(left, free, WIDE, TALL, 12, all)).toBe(nil)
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
