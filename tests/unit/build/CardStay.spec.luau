--!strict
-- When the inspect card lets go of its building: the mouse too long on the way to it, the building gone, or the player on
-- another floor. How that plays out frame by frame is in Inspect.spec.

local CardStay = require("../../../src/client/build/CardStay")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("CardStay.waits", function()
	-- How long the card waits for a mouse that is `awayAt(t)` from it, t seconds after it left the building.
	local function waitFor(awayAt: (t: number) -> number): number
		local way = CardStay.newWay()
		CardStay.onBuilding(way, 100)
		for tick = 1, 500 do
			local t = tick / 100
			if not CardStay.waits(way, 100 + t, awayAt(t)) then
				return t
			end
		end
		return math.huge
	end

	it("waits half a second for a mouse that stops, or shakes", function()
		expect(waitFor(function()
			return 100
		end)).toBe(0.5)
		expect(waitFor(function(t)
			return 100 + math.round(t * 100) % 3
		end)).toBe(0.5)
	end)

	it("waits half a second more each time the mouse comes nearer than it has been", function()
		-- 40 pixels in 0.4 seconds, and then at rest.
		expect(waitFor(function(t)
			return 100 - math.min(t, 0.4) * 100
		end)).toBeCloseTo(0.9, 0.05)
	end)

	it("doesn't wait longer for one that turns away, or circles", function()
		expect(waitFor(function(t)
			return if t < 0.2 then 100 - t * 100 else 80 + (t - 0.2) * 100
		end)).toBeCloseTo(0.7, 0.05)
		-- Round and round, between 60 and 100 away: once in as near as it goes, coming in again is nothing new.
		expect(waitFor(function(t)
			return 80 + 20 * math.cos(t * 2 * math.pi / 0.4)
		end)).toBeCloseTo(0.7, 0.05)
	end)

	it("waits two seconds at the most", function()
		expect(waitFor(function(t)
			return 500 - t * 100
		end)).toBe(2)
	end)

	it("starts again from the building", function()
		local way = CardStay.newWay()
		expect(CardStay.waits(way, 100, 50)).toBe(false)
		CardStay.onBuilding(way, 100)
		expect(CardStay.waits(way, 100.4, 50)).toBe(true)
		CardStay.onBuilding(way, 103)
		expect(CardStay.waits(way, 103.4, 90)).toBe(true)
	end)
end)

describe("CardStay.isLeft", function()
	local drill = { typeId = "drill", floor = 5, x = 11, z = 14 }
	local function at(changes: { [string]: any }): any
		local other: any = table.clone(drill)
		for key, value in changes do
			other[key] = value
		end
		return other
	end

	it("keeps a building on the player's floor, upgraded or not", function()
		expect(CardStay.isLeft(drill, 2, at({ tier = 3 }), 2, 5)).toBe(false)
	end)

	it("lets go when the player is on another floor, or off the plot", function()
		expect(CardStay.isLeft(drill, 2, drill, 2, 6)).toBe(true)
		expect(CardStay.isLeft(drill, 2, drill, nil, nil)).toBe(true)
		expect(CardStay.isLeft(drill, 2, drill, 3, 5)).toBe(true)
	end)

	it("lets go when the building is gone, or its id is something else's", function()
		expect(CardStay.isLeft(drill, 2, nil, 2, 5)).toBe(true)
		expect(CardStay.isLeft(drill, 2, at({ typeId = "forge" }), 2, 5)).toBe(true)
		expect(CardStay.isLeft(drill, 2, at({ x = 3 }), 2, 5)).toBe(true)
		expect(CardStay.isLeft(drill, 2, at({ floor = 4 }), 2, 5)).toBe(true)
	end)
end)
