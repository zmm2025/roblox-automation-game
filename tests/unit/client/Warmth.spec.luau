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

describe("Warmth.breath", function()
	it("breathes slowly between 0 and 1", function()
		local low, high = math.huge, -math.huge
		local turns = 0
		local last = Warmth.breath(0, 2.4, false)
		local rising = true
		for frame = 1, 600 do
			local value = Warmth.breath(frame / 60, 2.4, false)
			low, high = math.min(low, value), math.max(high, value)
			if rising and value < last then
				turns += 1
			end
			rising = value >= last
			last = value
		end
		expect(low >= 0 and high <= 1).toBe(true)
		-- Ten seconds at one breath every 2.4 s: about four peaks, far from a strobe.
		expect(turns <= 5).toBe(true)
	end)

	it("holds still for players who asked for less motion", function()
		expect(Warmth.breath(0.3, 2.4, true)).toBe(0.5)
		expect(Warmth.breath(1.7, 2.4, true)).toBe(0.5)
	end)
end)
