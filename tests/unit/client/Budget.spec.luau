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

describe("furthest, kept", function()
	local function counts(filled: { [number]: number }): { number }
		local list = table.create(Budget.BANDS, 0)
		for band, count in filled do
			list[band] = count
		end
		return list
	end

	it("keeps the band it draws to while a few items too many come in", function()
		-- 100 fit. With 104 the furthest band would be 2, but 3 is kept as it is only a little over.
		local filled = counts({ [1] = 50, [2] = 50, [3] = 4 })
		expect(Budget.furthest(filled, 100)).toBe(2)
		expect(Budget.furthest(filled, 100, 3)).toBe(3)
	end)

	it("lets it go once it holds too many", function()
		local filled = counts({ [1] = 50, [2] = 50, [3] = 40 })
		expect(Budget.furthest(filled, 100, 3)).toBe(2)
	end)

	it("reaches further at once when there is room", function()
		local filled = counts({ [1] = 10, [2] = 10 })
		expect(Budget.furthest(filled, 100, 1)).toBe(Budget.BANDS)
	end)

	it("doesn't blink as items cross a band's edge", function()
		-- Items going back and forth over the edge of band 3: the band drawn to never changes.
		local drawn = Budget.furthest(counts({ [1] = 60, [2] = 30, [3] = 5 }), 100)
		local first = drawn
		for tick = 1, 20 do
			local over = if tick % 2 == 0 then 5 else 12
			drawn = Budget.furthest(counts({ [1] = 60, [2] = 30 + over, [3] = 5 }), 100, drawn)
			expect(drawn).toBe(first)
		end
	end)
end)
