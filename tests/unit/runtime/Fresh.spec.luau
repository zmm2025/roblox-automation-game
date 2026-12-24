--!strict
-- The server's random numbers.

local harness = require("../../harness")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function numbers(secret: number, count: number): { number }
	local fresh = place.start({ quiet = true, secret = secret }).server("src/server/sim/Fresh")
	local list = {}
	for i = 1, count do
		list[i] = fresh.number()
	end
	return list
end

describe("the server's random numbers", function()
	it("are whole, of 32 bits, and spread evenly", function()
		local high, last = 0, 0
		local list = numbers(1, 20_000)
		for _, number in list do
			assert(number % 1 == 0 and number >= 0 and number < 2 ^ 32, "not a 32-bit number")
			high += if number >= 2 ^ 31 then 1 else 0
			last += number % 2
		end
		expect(high / #list).toBeCloseTo(0.5, 0.015)
		expect(last / #list).toBeCloseTo(0.5, 0.015)
	end)

	it("don't repeat, and are others with another secret", function()
		local seen: { [number]: boolean } = {}
		local again = 0
		for _, secret in { 1, 2 } do
			for _, number in numbers(secret, 2_000) do
				again += if seen[number] then 1 else 0
				seen[number] = true
			end
		end
		expect(again).toBe(0)
	end)

	it("are the same every run in a test", function()
		expect(numbers(5, 20)).toEqual(numbers(5, 20))
	end)
end)
