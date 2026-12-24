--!strict

local ArrivalTurn = require("../../../src/client/camera/ArrivalTurn")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function now(change: { [string]: any }?): ArrivalTurn.Now
	local state: any = { following = true, building = false, holding = false, quiet = 5 }
	for key, value in change or {} :: { [string]: any } do
		state[key] = value
	end
	return state
end

describe("a ride turning the camera", function()
	it("does so for a player who only rode", function()
		expect(ArrivalTurn.allowed(now())).toBe(true)
	end)

	it("never takes it from a player who is turning it", function()
		expect(ArrivalTurn.allowed(now({ holding = true }))).toBe(false)
		expect(ArrivalTurn.allowed(now({ quiet = 0 }))).toBe(false)
		expect(ArrivalTurn.allowed(now({ quiet = ArrivalTurn.QUIET_SECONDS - 0.01 }))).toBe(false)
	end)

	it("leaves it alone in build mode and in a camera scene", function()
		expect(ArrivalTurn.allowed(now({ building = true }))).toBe(false)
		expect(ArrivalTurn.allowed(now({ following = false }))).toBe(false)
	end)

	it("looks as far up or down as before", function()
		for _, lookY in { -1, -0.6, 0, 0.3 } do
			local x, y, z = ArrivalTurn.look(lookY, 0.6, -0.8)
			expect(y).toBe(lookY)
			expect(x ^ 2 + y ^ 2 + z ^ 2).toBeCloseTo(1, 6)
			expect(x * 0.8 + z * 0.6).toBeCloseTo(0, 6)
		end
	end)
end)
