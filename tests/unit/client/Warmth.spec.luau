--!strict

local Warmth = require("../../../src/client/factory/Warmth")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local FRAME = 1 / 60

-- Runs a glow for `seconds`, with a kick every `every` seconds, and returns the lowest and highest it was over the
-- last half.
local function run(seconds: number, every: number): (number, number)
	local warmth = Warmth.new()
	local low, high = math.huge, -math.huge
	local untilKick = 0
	local frames = math.floor(seconds / FRAME)
	for frame = 1, frames do
		untilKick -= FRAME
		if untilKick <= 0 then
			Warmth.kick(warmth)
			untilKick += every
		end
		local level = Warmth.step(warmth, FRAME)
		if frame > frames / 2 then
			low = math.min(low, level)
			high = math.max(high, level)
		end
	end
	return low, high
end

describe("Warmth", function()
	it("starts dark", function()
		expect(Warmth.step(Warmth.new(), FRAME)).toBe(0)
	end)

	it("glows steadily under a steady stream, never strobing", function()
		-- Four sales a second, a busy factory.
		local low, high = run(20, 0.25)
		expect(low > 0.3).toBe(true)
		expect(high - low < 0.1).toBe(true)
	end)

	it("doesn't jump with one kick", function()
		local warmth = Warmth.new()
		Warmth.kick(warmth)
		local level = Warmth.step(warmth, FRAME)
		expect(level < 0.05).toBe(true)
	end)

	it("cools off when things stop", function()
		local warmth = Warmth.new()
		for _ = 1, 10 do
			Warmth.kick(warmth)
		end
		for _ = 1, 60 * 10 do
			Warmth.step(warmth, FRAME)
		end
		expect(warmth.level).toBe(0)
	end)

	it("never goes past full", function()
		local warmth = Warmth.new()
		for _ = 1, 100 do
			Warmth.kick(warmth, 3)
			expect(Warmth.step(warmth, FRAME) <= 1).toBe(true)
		end
	end)
end)
