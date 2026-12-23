--!strict
-- The frame probe costs the game nothing when it is off, which it is everywhere but a Studio playtest that asks for it.

local harness = require("../../harness")
local place = require("../../place")

local it, expect = harness.it, harness.expect

local FrameProbe = place.load("src/client/FrameProbe")

it("hands back the very function it is given", function()
	local function step() end
	expect(FrameProbe.wrap("factory", step)).toBe(step)
end)

it("does not read the clock or count anything", function()
	expect(FrameProbe.mark()).toBe(0)
	FrameProbe.add("factory/items", 0)
end)

it("starts nothing", function()
	-- With the probe off, start returns before it would connect a loop or make the BindableFunction.
	FrameProbe.start()
	expect(FrameProbe.mark()).toBe(0)
end)
