--!strict

local TopRow = require("../../../src/client/ui/TopRow")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- The event chip: with its name and time, with only its time, and only its icon.
local function eventItem(height: number, full: number): TopRow.Item
	return {
		id = "event",
		forms = {
			{ width = full, height = height },
			{ width = height * 3.4, height = height },
			{ width = height * 1.1, height = height },
		},
	}
end

local function chip(id: string, height: number, full: number, short: number): TopRow.Item
	return { id = id, forms = { { width = full, height = height }, { width = short, height = height } } }
end

-- A row 800 wide with something at each side, leaving `room` in the middle.
local function between(room: number, items: { TopRow.Item }): TopRow.Input
	return {
		width = 800,
		centre = 400,
		top = 4,
		rowHeight = 28,
		gap = 6,
		obstacles = {
			{ left = 0, top = 0, right = 400 - room / 2 - 6, bottom = 40 },
			{ left = 400 + room / 2 + 6, top = 0, right = 800, bottom = 40 },
		},
		items = items,
	}
end

describe("the HUD's top row", function()
	it("puts the chips side by side in one row, in order, in the middle", function()
		local input: TopRow.Input = {
			width = 1280,
			centre = 640,
			top = 9,
			rowHeight = 40,
			gap = 6,
			obstacles = {},
			items = { eventItem(40, 300), chip("vein", 40, 220, 110), chip("power", 40, 240, 130) },
		}
		local placed = TopRow.place(input)
		expect(TopRow.overlapping(placed, {})).toBe(false)
		for _, one in placed do
			expect(one.row).toBe(1)
			expect(one.form).toBe(1)
			expect(one.y).toBe(9)
		end
		expect(placed.event.x < placed.vein.x).toBe(true)
		expect(placed.vein.x < placed.power.x).toBe(true)
		-- The row as a whole is in the middle.
		local left, right = placed.event.x, placed.power.x + placed.power.width
		expect(math.abs((left + right) / 2 - 640) < 1).toBe(true)
	end)

	it("never stacks chips down the middle while they fit side by side in a smaller form", function()
		local items = { eventItem(28, 250), chip("vein", 28, 180, 90), chip("overcharge", 28, 160, 70) }
		local placed = TopRow.place(between(420, items))
		for _, one in placed do
			expect(one.row).toBe(1)
		end
		expect(TopRow.overlapping(placed, between(420, items).obstacles)).toBe(false)
	end)

	it("shrinks the last chips first, so the first keep their words longest", function()
		local items = { eventItem(28, 250), chip("vein", 28, 180, 90), chip("overcharge", 28, 160, 70) }
		-- All three in full need 602: with 520 only the last gives up its words.
		local placed = TopRow.place(between(520, items))
		expect(placed.event.form).toBe(1)
		expect(placed.vein.form).toBe(1)
		expect(placed.overcharge.form).toBe(2)
		-- With less, the one before it does too, before the event chip loses its name.
		placed = TopRow.place(between(430, items))
		expect(placed.event.form).toBe(1)
		expect(placed.vein.form).toBe(2)
		expect(placed.overcharge.form).toBe(2)
	end)

	it("shortens the event chip to its time, then to its icon, when there isn't room", function()
		expect(TopRow.place(between(300, { eventItem(28, 250) })).event.form).toBe(1)
		expect(TopRow.place(between(120, { eventItem(28, 250) })).event.form).toBe(2)
		local narrowest = TopRow.place(between(40, { eventItem(28, 250) }))
		expect(narrowest.event.form).toBe(3)
		expect(narrowest.event.row).toBe(1)
	end)

	it("starts a second row only when even the smallest forms don't fit in one", function()
		local items = { eventItem(28, 250), chip("vein", 28, 180, 90), chip("overcharge", 28, 160, 70) }
		local input = between(150, items)
		local placed = TopRow.place(input)
		expect(placed.event.row).toBe(1)
		expect(placed.overcharge.row).toBe(2)
		expect(TopRow.overlapping(placed, input.obstacles)).toBe(false)
		expect(placed.overcharge.y >= placed.event.y + placed.event.height).toBe(true)
	end)

	it("moves a chip down below whatever is in the way when even its smallest doesn't fit", function()
		local input = between(10, { eventItem(28, 250) })
		local placed = TopRow.place(input)
		expect(placed.event.y >= 40).toBe(true)
		expect(placed.event.form).toBe(1)
		expect(TopRow.overlapping(placed, input.obstacles)).toBe(false)
	end)

	it("keeps out of something across the middle", function()
		local obstacles = { { left = 300, top = 0, right = 500, bottom = 30 } }
		local placed = TopRow.place({
			width = 800,
			centre = 400,
			top = 0,
			rowHeight = 28,
			gap = 6,
			obstacles = obstacles,
			items = { eventItem(28, 250) },
		})
		expect(TopRow.overlapping(placed, obstacles)).toBe(false)
	end)

	it("sets a chip shorter than the row in the middle of it", function()
		local placed = TopRow.place({
			width = 800,
			centre = 400,
			top = 10,
			rowHeight = 40,
			gap = 6,
			obstacles = {},
			items = { { id = "small", forms = { { width = 100, height = 30 } } } },
		})
		expect(placed.small.y).toBe(15)
		expect(TopRow.bottom(placed)).toBe(45)
	end)

	it("places nothing when there is nothing to place", function()
		local placed = TopRow.place({
			width = 800,
			centre = 400,
			top = 0,
			rowHeight = 28,
			gap = 6,
			obstacles = {},
			items = {},
		})
		expect((next(placed))).toBe(nil)
		expect(TopRow.bottom(placed)).toBe(0)
	end)
end)
