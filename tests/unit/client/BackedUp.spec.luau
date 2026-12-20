--!strict
-- When to teach clearing a Belt.

local BackedUp = require("../../../src/client/play/BackedUp")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function seen(full: boolean, busy: number, stopped: boolean?): { BackedUp.Seen }
	return { { id = 7, full = full, busy = busy, stopped = stopped == true } }
end

describe("a backed-up Belt", function()
	it("is told once its run has stayed full for SECONDS while the machine works flat out", function()
		local state = BackedUp.new()
		expect(BackedUp.step(state, seen(true, 1), 100)).toBe(nil)
		expect(BackedUp.step(state, seen(true, 0.97), 100 + BackedUp.SECONDS - 1)).toBe(nil)
		expect(BackedUp.step(state, seen(true, 1), 100 + BackedUp.SECONDS)).toBe(7)
	end)

	it("starts again when the run has room, or the machine slows or stops", function()
		for _, broken in { seen(false, 1), seen(true, 0.5), seen(true, 1, true), {} } do
			local state = BackedUp.new()
			BackedUp.step(state, seen(true, 1), 0)
			BackedUp.step(state, broken, BackedUp.SECONDS - 1)
			expect(BackedUp.step(state, seen(true, 1), BackedUp.SECONDS)).toBe(nil)
		end
	end)
end)
