--!strict

local VisualFx = require("../../../src/shared/rules/VisualFx")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("VisualFx", function()
	it("does everything at Full", function()
		local full = VisualFx.of(VisualFx.FULL)
		expect(full.shake).toBe(1)
		expect(full.flashes).toBe(true)
		expect(full.freezes).toBe(true)
		expect(full.still).toBe(false)
		expect(VisualFx.particles(VisualFx.FULL, 12)).toBe(12)
	end)

	it("takes out shake, flashes and freezes at Reduced, and halves particles", function()
		local reduced = VisualFx.of(VisualFx.REDUCED)
		expect(reduced.shake).toBe(0)
		expect(reduced.flashes).toBe(false)
		expect(reduced.freezes).toBe(false)
		expect(reduced.still).toBe(false)
		expect(VisualFx.particles(VisualFx.REDUCED, 12)).toBe(6)
	end)

	it("keeps the camera still at Minimal, with only a few particles and no confetti", function()
		local minimal = VisualFx.of(VisualFx.MINIMAL)
		expect(minimal.still).toBe(true)
		expect(minimal.shake).toBe(0)
		expect(minimal.flashes).toBe(false)
		expect(minimal.confetti).toBe(0)
		expect(VisualFx.particles(VisualFx.MINIMAL, 40)).toBe(8)
	end)

	it("steps down from level to level", function()
		for level = 2, #VisualFx.NAMES do
			local before, now = VisualFx.of(level - 1), VisualFx.of(level)
			expect(now.particles <= before.particles).toBe(true)
			expect(now.confetti <= before.confetti).toBe(true)
			expect(now.shake <= before.shake).toBe(true)
		end
	end)

	it("never takes away the last particle at a level that keeps some", function()
		expect(VisualFx.particles(VisualFx.MINIMAL, 1)).toBe(1)
		expect(VisualFx.particles(VisualFx.FULL, 0)).toBe(0)
	end)
end)
