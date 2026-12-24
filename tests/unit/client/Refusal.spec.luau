--!strict

local Refusal = require("../../../src/client/state/Refusal")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("a refusal over the price", function()
	it("is believed until more cash has come than there was, and it is enough", function()
		local cash, price = 100, 80
		local still = Refusal.tooDear(function()
			return cash
		end, function()
			return cash >= price
		end)
		-- The cash here looks like enough: what was bought just before isn't paid for yet.
		expect(still()).toBe(true)
		cash = 20
		expect(still()).toBe(true)
		cash = 79
		expect(still()).toBe(true)
		-- Enough now, though less than the cash of before.
		cash = 80
		expect(still()).toBe(false)
	end)

	it("follows the price as it is now", function()
		local cash, price = 100, 80
		local still = Refusal.tooDear(function()
			return cash
		end, function()
			return cash >= price
		end)
		cash, price = 120, 170
		expect(still()).toBe(true)
		cash = 170
		expect(still()).toBe(false)
	end)
end)
