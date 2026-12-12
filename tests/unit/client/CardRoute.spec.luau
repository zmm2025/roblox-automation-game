--!strict

local CardRoute = require("../../../src/client/state/CardRoute")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("CardRoute.of", function()
	it("shows a card in the middle while playing", function()
		expect(CardRoute.of({ building = false, revealing = false })).toBe("card")
	end)

	it("says it in the notices while building, never over what's being built", function()
		expect(CardRoute.of({ building = true, revealing = false })).toBe("lane")
	end)

	it("waits for a rare find's reveal to be over", function()
		expect(CardRoute.of({ building = false, revealing = true })).toBe("wait")
		expect(CardRoute.of({ building = true, revealing = true })).toBe("wait")
	end)
end)
