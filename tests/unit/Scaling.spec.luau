--!strict

local Scaling = require("../../src/client/ui/Scaling")
local harness = require("../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- Sizes are of the whole screen, Roblox's top bar included.
describe("Scaling", function()
	it("gives a mouse the regular layout however short the window is", function()
		-- Studio's viewport on the owner's PC, and the same window made shorter.
		for _, size in { { 1528, 546 }, { 1528, 488 }, { 1280, 420 } } do
			local scaling = Scaling.compute(size[1], size[2], false)
			expect(scaling.compact).toBe(false)
			-- All 600 design pixels of height fit.
			expect(size[2] / scaling.scale >= 600 - 0.001).toBe(true)
		end
		expect(Scaling.compute(1528, 546, false).scale).toBeCloseTo(0.91, 0.005)
	end)

	it("shows a 1080p monitor bigger than designed, so it isn't tiny", function()
		local scaling = Scaling.compute(1920, 1080, false)
		expect(scaling.compact).toBe(false)
		expect(scaling.scale).toBeCloseTo(1.5, 0.005)
	end)

	it("fits a laptop and a 720p window to their width", function()
		expect(Scaling.compute(1366, 768, false).scale).toBeCloseTo(1366 / 1280, 0.001)
		expect(Scaling.compute(1280, 720, false).scale).toBe(1)
	end)

	it("uses the phone layout on phones in landscape", function()
		for _, size in { { 844, 390 }, { 667, 375 }, { 800, 360 }, { 932, 430 } } do
			local scaling = Scaling.compute(size[1], size[2], true)
			expect(scaling.compact).toBe(true)
			-- The smallest button is 44 design pixels.
			expect(scaling.scale >= 0.9).toBe(true)
		end
		expect(Scaling.compute(844, 390, true).scale).toBeCloseTo(1.083, 0.005)
	end)

	it("uses the phone layout on anything narrow, touch or not", function()
		expect(Scaling.compute(700, 900, false).compact).toBe(true)
		expect(Scaling.compute(767, 500, false).compact).toBe(true)
		expect(Scaling.compute(768, 500, false).compact).toBe(false)
	end)

	it("uses the full layout on tablets", function()
		local scaling = Scaling.compute(1180, 820, true)
		expect(scaling.compact).toBe(false)
		expect(scaling.scale).toBeCloseTo(0.92, 0.005)
	end)

	it("fits both ways on odd shapes", function()
		expect(Scaling.compute(3440, 1440, false).scale).toBeCloseTo(1440 / 600)
		expect(Scaling.compute(1280, 1200, false).scale).toBe(1)
	end)

	it("never gets too small to read or too big to fit", function()
		expect(Scaling.compute(320, 200, true).scale).toBe(0.9)
		expect(Scaling.compute(900, 200, false).scale).toBe(0.6)
		expect(Scaling.compute(7680, 4320, false).scale).toBe(2.4)
	end)
end)
