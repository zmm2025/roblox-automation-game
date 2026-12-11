--!strict

local Motion = require("../../../src/client/factory/Motion")
local harness = require("../../harness")

local it, expect = harness.it, harness.expect

local function highest(curve: (t: number) -> number): number
	local most = -math.huge
	for i = 0, 100 do
		most = math.max(most, curve(i / 100))
	end
	return most
end

it("pops in with an overshoot", function()
	expect(Motion.popIn(0)).toBeCloseTo(0.6)
	expect(Motion.popIn(1)).toBe(1)
	expect(highest(Motion.popIn)).toBeCloseTo(1.1, 0.01)
end)

it("pops out to almost nothing", function()
	expect(Motion.popOut(0)).toBeCloseTo(1)
	expect(Motion.popOut(1) > 0 and Motion.popOut(1) < 0.05).toBe(true)
end)

it("brings items out with an overshoot and takes them in without", function()
	expect(Motion.itemOut(0)).toBeCloseTo(0.25, 0.01)
	expect(Motion.itemOut(1)).toBe(1)
	expect(highest(Motion.itemOut) > 1.02).toBe(true)
	expect(Motion.itemIn(0)).toBe(1)
	expect(highest(Motion.itemIn)).toBe(1)
end)

it("drops the hammer as the craft finishes", function()
	expect(Motion.hammer(0)).toBe(1)
	expect(Motion.hammer(0.8)).toBe(0)
	expect(Motion.hammer(1)).toBeCloseTo(1)
	expect(Motion.hammer(0.95) < 0.3).toBe(true)
end)

it("spins an upgrade once round, ending up as it was", function()
	local size, turn = Motion.upgrade(0)
	expect(size > 1).toBe(true)
	expect(turn).toBe(0)
	size, turn = Motion.upgrade(0.999)
	expect(size).toBeCloseTo(1, 0.01)
	expect(turn).toBeCloseTo(2 * math.pi, 0.01)
	size, turn = Motion.upgrade(1)
	expect(size).toBe(1)
	expect(turn).toBe(0)
end)
