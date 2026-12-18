--!strict

local NoticeLane = require("../../../src/client/ui/NoticeLane")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- The lane on a monitor: from under the cards at 288 down to the corner at 500.
local function lane(rows: { number }, card: { top: number, bottom: number }?): NoticeLane.Lane
	return NoticeLane.place({ top = 288, bottom = 500, gap = 6, rows = rows, card = card })
end

describe("the notices' lane", function()
	it("puts each thing under the last, from the top of the lane, at full size", function()
		-- What was earned, the Look chip, the stuck-line chip, and a toast.
		local placed = lane({ 72, 44, 38, 40 })
		expect(placed.scale).toBe(1)
		expect(placed.hidden).toBe(false)
		expect(placed.tops).toEqual({ 288, 366, 416, 460 })
	end)

	it("never has two things in the same place", function()
		local rows = { 72, 44, 38, 40 }
		local placed = lane(rows)
		for index = 2, #rows do
			expect(placed.tops[index] >= placed.tops[index - 1] + rows[index - 1] * placed.scale).toBe(true)
		end
	end)

	it("puts a toast alone at the top of the lane", function()
		local placed = lane({ 40 })
		expect(placed.tops).toEqual({ 288 })
		expect(placed.scale).toBe(1)
	end)

	it("draws everything smaller, together, when the lane is too short for it all", function()
		local rows = { 100, 44, 38, 58 }
		local placed = lane(rows)
		expect(placed.hidden).toBe(false)
		expect(placed.scale < 1).toBe(true)
		expect(placed.scale >= NoticeLane.SMALLEST).toBe(true)
		-- The last still ends inside the lane.
		expect(placed.tops[4] + rows[4] * placed.scale <= 500 + 0.001).toBe(true)
	end)

	it("stops above a card for something new", function()
		local rows = { 44, 40 }
		local placed = lane(rows, { top = 388, bottom = 530 })
		expect(placed.hidden).toBe(false)
		expect(placed.tops[2] + rows[2] * placed.scale <= 388).toBe(true)
		-- A card that is not in its way changes nothing.
		expect(lane(rows, { top = 500, bottom = 590 }).tops).toEqual(lane(rows).tops)
	end)

	it("waits when there isn't room even at its smallest", function()
		local placed = NoticeLane.place({ top = 170, bottom = 190, gap = 4, rows = { 28, 28 } })
		expect(placed.hidden).toBe(true)
		expect(NoticeLane.place({ top = 170, bottom = 172, gap = 4, rows = { 28 } }).hidden).toBe(true)
	end)

	it("is not hidden when nothing is showing", function()
		local placed = NoticeLane.place({ top = 170, bottom = 160, gap = 4, rows = {} })
		expect(placed.hidden).toBe(false)
		expect(placed.scale).toBe(1)
	end)
end)

describe("a toast along the top", function()
	it("goes at the top at full size when the screen's window is well below it", function()
		local placed = NoticeLane.overScreen(6, 40, 63)
		expect(placed.tops).toEqual({ 6 })
		expect(placed.scale).toBe(1)
		expect(placed.hidden).toBe(false)
	end)

	it("is drawn smaller rather than over the window", function()
		local placed = NoticeLane.overScreen(6, 40, 38)
		expect(placed.hidden).toBe(false)
		expect(placed.scale).toBeCloseTo(0.8, 0.001)
		expect(placed.tops[1] + 40 * placed.scale <= 38).toBe(true)
	end)

	it("waits when the window leaves it no room", function()
		expect(NoticeLane.overScreen(6, 40, 20).hidden).toBe(true)
	end)
end)
