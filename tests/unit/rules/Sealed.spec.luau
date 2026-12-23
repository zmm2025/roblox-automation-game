--!strict

local Sealed = require("../../../src/shared/rules/Sealed")
local WorldConfig = require("../../../src/shared/WorldConfig")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("Sealed.isOff", function()
	it("finds someone standing on a layer deeper than they have opened", function()
		expect(Sealed.isOff(4, 3, true)).toBe(true)
		expect(Sealed.isOff(WorldConfig.LAYER_COUNT, 1, true)).toBe(true)
	end)

	it("leaves them be on an open layer, the Top Level, in the pool, or while falling", function()
		expect(Sealed.isOff(3, 3, true)).toBe(false)
		expect(Sealed.isOff(1, 1, true)).toBe(false)
		expect(Sealed.isOff(0, 1, true)).toBe(false)
		expect(Sealed.isOff(WorldConfig.LAYER_COUNT + 2, 1, true)).toBe(false)
		expect(Sealed.isOff(4, 3, false)).toBe(false)
	end)

	it("knows where the floors are", function()
		-- Standing on layer 4's surface, and just above it.
		local surface = WorldConfig.floorY(4)
		expect(WorldConfig.floorOfY(surface + 3)).toBe(4)
		expect(Sealed.isOff(WorldConfig.floorOfY(surface + 3), 3, true)).toBe(true)
		expect(WorldConfig.floorOfY(WorldConfig.RIM_Y + 3)).toBe(0)
	end)
end)

describe("Sealed.ledgeOpen", function()
	it("keeps the ledges of opened layers solid", function()
		expect(Sealed.ledgeOpen(1, 1)).toBe(true)
		expect(Sealed.ledgeOpen(3, 3)).toBe(true)
		expect(Sealed.ledgeOpen(2, 4)).toBe(true)
	end)

	it("lets the player through deeper ones", function()
		expect(Sealed.ledgeOpen(4, 3)).toBe(false)
		expect(Sealed.ledgeOpen(2, 1)).toBe(false)
	end)

	it("treats an unknown unlock as the first layer", function()
		expect(Sealed.ledgeOpen(1, 0)).toBe(true)
		expect(Sealed.ledgeOpen(2, 0)).toBe(false)
	end)
end)

describe("Sealed.watch", function()
	it("moves them only once they've been found there a few checks in a row", function()
		local count, move = 0, false
		for _ = 1, Sealed.CHECKS - 1 do
			count, move = Sealed.watch(count, true)
			expect(move).toBe(false)
		end
		count, move = Sealed.watch(count, true)
		expect(move).toBe(true)
		expect(count).toBe(0)
	end)

	it("starts again when they're not there", function()
		local count = Sealed.watch(0, true)
		count = Sealed.watch(count, false)
		expect(count).toBe(0)
	end)

	it("moves them within a second or two", function()
		expect(Sealed.CHECKS * Sealed.CHECK_SECONDS <= 2).toBe(true)
	end)
end)
