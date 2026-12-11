--!strict

local Scaling = require("../../src/client/ui/Scaling")
local harness = require("../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- Sizes are of the safe area, below the top bar.
describe("Scaling", function()
	it("shows a 1080p monitor bigger than designed, so it isn't tiny", function()
		local scaling = Scaling.compute(1920, 1022)
		expect(scaling.compact).toBe(false)
		expect(scaling.scale).toBeCloseTo(1.5, 1)
	end)

	it("uses the phone layout on phones in landscape", function()
		for _, size in { { 800, 302 }, { 760, 344 }, { 667, 317 } } do
			local scaling = Scaling.compute(size[1], size[2])
			expect(scaling.compact).toBe(true)
			-- The smallest button is 45 design pixels.
			expect(scaling.scale >= 0.88).toBe(true)
		end
	end)

	it("uses the full layout on tablets", function()
		local scaling = Scaling.compute(1180, 762)
		expect(scaling.compact).toBe(false)
		expect(scaling.scale).toBeCloseTo(0.92, 1)
	end)

	it("fits both ways on odd shapes", function()
		expect(Scaling.compute(3440, 1382).scale).toBeCloseTo(1382 / 664)
		expect(Scaling.compute(1280, 1200).scale).toBe(1)
	end)

	it("never gets too small to tap or too big to fit", function()
		expect(Scaling.compute(320, 200).scale).toBe(0.9)
		expect(Scaling.compute(7680, 4320).scale).toBe(2.4)
	end)
end)
