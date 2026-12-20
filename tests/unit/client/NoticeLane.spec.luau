--!strict

local NoticeLane = require("../../../src/client/ui/NoticeLane")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- The column on a monitor: from just above the bottom edge at 700 up to no higher than 330.
local function lane(rows: { number }): NoticeLane.Lane
	return NoticeLane.place({ top = 330, bottom = 700, gap = 8, rows = rows })
end

describe("the notices' column", function()
	it("stacks each thing over the last, from the bottom of the column, at full size", function()
		-- A tip, the card for a find, the Look chip, the stuck-line chip, and a toast.
		local placed = lane({ 36, 96, 44, 38, 40 })
		expect(placed.scale).toBe(1)
		expect(placed.hidden).toBe(false)
		expect(placed.tops).toEqual({ 664, 560, 508, 462, 414 })
	end)

	it("never has two things in the same place", function()
		local rows = { 36, 96, 44, 38, 40 }
		local placed = lane(rows)
		for index = 2, #rows do
			expect(placed.tops[index] + rows[index] * placed.scale <= placed.tops[index - 1]).toBe(true)
		end
	end)

	it("puts a toast alone at the foot of the column", function()
		local placed = lane({ 40 })
		expect(placed.tops).toEqual({ 660 })
		expect(placed.scale).toBe(1)
	end)

	it("draws everything smaller, together, when the column is too short for it all", function()
		local rows = { 36, 142, 44, 38, 58 }
		local placed = NoticeLane.place({ top = 420, bottom = 700, gap = 8, rows = rows })
		expect(placed.hidden).toBe(false)
		expect(placed.scale < 1).toBe(true)
		expect(placed.scale >= NoticeLane.SMALLEST).toBe(true)
		-- The top one still starts inside the column.
		expect(placed.tops[#rows] >= 420 - 0.001).toBe(true)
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

	it("leaves the top right to the quest cards", function()
		expect(NoticeLane.TOP_RIGHT).toEqual({ "order", "guide", "rush" })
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
