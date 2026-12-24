--!strict
-- The line of what goes in and comes out on the inspect card: it stays inside the card, whatever it says.

local FlowLayout = require("../../../src/client/ui/hud/FlowLayout")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- The room inside the card, and how wide text comes out, measured in Studio: see hud/InspectCard.
local ROOM = 280
local ARROW = 11
local SHORT, LONG = 60.5, 70.6 -- "408/min" and "1,224/min"
local MAKES, MAKES_PHONE = 43, 53.2 -- "Makes"

describe("FlowLayout", function()
	it("is as tall as the taller side, with a gap between its pictures", function()
		local function height(inputs: number, outputs: number): number
			return FlowLayout.fit({
				before = 0,
				inputs = table.create(inputs, SHORT),
				outputs = table.create(outputs, SHORT),
				arrow = ARROW,
			}, ROOM).height
		end
		expect(height(0, 1)).toBe(30)
		expect(height(1, 1)).toBe(30)
		expect(height(2, 1)).toBe(58)
		expect(height(1, 2)).toBe(58)
		expect(height(3, 1)).toBe(86)
		-- No more than it shows.
		expect(height(5, 1)).toBe(86)
	end)

	it("keeps pictures without numbers side by side, on one row", function()
		expect(FlowLayout.stacks({ SHORT, SHORT })).toBe(true)
		expect(FlowLayout.stacks({ 0, 0, 0 })).toBe(false)
		-- An ore rock's pickaxe, and its Drill with "2x".
		expect(FlowLayout.stacks({ 0, 17.6 })).toBe(false)
		local makes = FlowLayout.fit({ before = MAKES, inputs = {}, outputs = { 0, 0, 0 }, arrow = ARROW }, ROOM)
		expect(makes.height).toBe(30)
		expect(math.abs(makes.width - (MAKES * FlowLayout.TEXT_SLACK + 8 + 3 * 26 + 2 * 8)) < 0.001).toBe(true)
		expect(makes.scale).toBe(1)
	end)

	it("draws every machine's rates at full size", function()
		for count = 1, 3 do
			local inputs = table.create(count, LONG)
			local fit = FlowLayout.fit({ before = 0, inputs = inputs, outputs = { LONG }, arrow = ARROW }, ROOM)
			expect(fit.scale).toBe(1)
			expect(fit.width < ROOM).toBe(true)
		end
	end)

	it("is no wider with more pictures on a side", function()
		local one = FlowLayout.fit({ before = 0, inputs = { SHORT }, outputs = { SHORT }, arrow = ARROW }, ROOM)
		local three =
			FlowLayout.fit({ before = 0, inputs = { SHORT, SHORT, SHORT }, outputs = { SHORT }, arrow = ARROW }, ROOM)
		expect(three.width).toBe(one.width)
	end)

	it("keeps the widest line inside the card, with words before it, even where text comes out wide", function()
		for _, before in { MAKES, MAKES_PHONE } do
			local fit = FlowLayout.fit(
				{ before = before, inputs = { LONG, LONG, LONG }, outputs = { LONG, LONG }, arrow = ARROW },
				ROOM
			)
			-- What Studio draws at most: every text as much wider than it measures as the slack allows.
			local slack = FlowLayout.TEXT_SLACK
			local column = FlowLayout.ICON + FlowLayout.NUMBER_GAP + LONG * slack
			local drawn = (before + ARROW) * slack + 2 * column + 3 * FlowLayout.GAP
			expect(drawn * fit.scale <= ROOM + 0.001).toBe(true)
			-- And it still reads: hardly smaller than the rest.
			expect(fit.scale > 0.9).toBe(true)
		end
	end)

	it("counts a side with nothing on it as nothing", function()
		expect(FlowLayout.fit({ before = 0, inputs = {}, outputs = { 0 }, arrow = ARROW }, ROOM).width).toBe(26)
		expect(FlowLayout.fit({ before = 0, inputs = {}, outputs = {}, arrow = ARROW }, ROOM).scale).toBe(1)
	end)
end)
