--!strict

local LabelLayout = require("../../../src/client/ui/LabelLayout")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 0.01
end

describe("LabelLayout.pixels", function()
	it("draws a label as big as its studs, up close", function()
		-- 2 studs high, 10 studs away, 70 degrees, 685 pixels: about 98 pixels.
		local width, height = LabelLayout.pixels(9, 2, 10, 70, 685)
		local perStud = 685 / (2 * 10 * math.tan(math.rad(35)))
		expect(near(height, 2 * perStud)).toBe(true)
		expect(near(width, 9 * perStud)).toBe(true)
	end)

	it("keeps a label readable far away, at any zoom, in the same shape", function()
		local width, height = LabelLayout.pixels(9, 2, 300, 70, 428)
		expect(near(height, LabelLayout.MIN_HEIGHT)).toBe(true)
		expect(near(width / height, 4.5)).toBe(true)
		expect(near(select(2, LabelLayout.pixels(2, 2, 300, 70, 428, 40)), 40)).toBe(true)
	end)
end)

describe("LabelLayout.stack", function()
	it("leaves labels that don't touch where they are", function()
		local lifts = LabelLayout.stack({
			{ x = 100, y = 100, width = 80, height = 20, priority = 1 },
			{ x = 300, y = 100, width = 80, height = 20, priority = 1 },
		})
		expect(lifts).toEqual({ 0, 0 })
	end)

	it("moves the less important of two overlapping labels up out of the way", function()
		local lifts = LabelLayout.stack({
			{ x = 100, y = 100, width = 120, height = 24, priority = 1 },
			{ x = 130, y = 104, width = 120, height = 24, priority = 3 },
		})
		expect(lifts).toEqual({ 1, 0 })
	end)

	it("stacks several in one place so that none overlap", function()
		local rects = {}
		for i = 1, 3 do
			rects[i] = { x = 200, y = 200, width = 100, height = 20, priority = 1 }
		end
		local lifts = LabelLayout.stack(rects)
		table.sort(lifts)
		expect(lifts).toEqual({ 0, 1, 2 })
	end)
end)
