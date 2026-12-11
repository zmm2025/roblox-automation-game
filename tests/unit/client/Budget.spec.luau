--!strict

local Budget = require("../../../src/client/factory/Budget")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("band", function()
	it("puts nearer things first", function()
		local last = 0
		for studs = 0, 200, 4 do
			local band = Budget.band(studs, 0) :: number
			expect(band > last).toBe(true)
			last = band
		end
	end)

	it("puts the camera's floor before the ones next to it", function()
		expect((Budget.band(100_000, 0) :: number) < (Budget.band(0, 1) :: number)).toBe(true)
		expect(Budget.band(0, 2)).toBe(nil)
	end)

	it("stays in range", function()
		expect(Budget.band(0, 0)).toBe(1)
		expect(Budget.band(100_000, 1)).toBe(Budget.BANDS)
	end)
end)

describe("furthest", function()
	local function counts(filled: { [number]: number }): { number }
		local list = table.create(Budget.BANDS, 0)
		for band, count in filled do
			list[band] = count
		end
		return list
	end

	it("takes in everything when there is room", function()
		expect(Budget.furthest(counts({ [3] = 10, [90] = 5 }), 100)).toBe(Budget.BANDS)
	end)

	it("stops at the band that fills up", function()
		expect(Budget.furthest(counts({ [1] = 100, [2] = 100, [5] = 100 }), 150)).toBe(2)
		expect(Budget.furthest(counts({ [1] = 100, [2] = 100, [5] = 100 }), 100)).toBe(1)
	end)
end)
