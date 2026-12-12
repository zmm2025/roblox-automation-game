--!strict

local Stall = require("../../../src/client/factory/Stall")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function facts(changes: { [string]: any }): Stall.Facts
	local made: any = { kind = "machine", status = "IdleNoInput", taken = true, sinceCraft = 0, sincePass = 999 }
	for key, value in changes do
		made[key] = value
	end
	return made
end

describe("Stall.reason", function()
	it("tells a drill with nothing after it from one whose line is full", function()
		expect(Stall.reason(facts({ kind = "drill", status = "BlockedOutput", taken = false }))).toBe("notConnected")
		expect(Stall.reason(facts({ kind = "drill", status = "BlockedOutput", taken = true }))).toBe("outputBlocked")
		expect(Stall.reason(facts({ kind = "drill", status = "BlockedOutput", taken = nil }))).toBe("outputBlocked")
	end)

	it("says nothing about a drill or machine that is working", function()
		expect(Stall.reason(facts({ kind = "drill", status = "Working" }))).toBe(nil)
		expect(Stall.reason(facts({ status = "Working", sinceCraft = 500 }))).toBe(nil)
	end)

	it("gives a machine a moment between crafts", function()
		expect(Stall.reason(facts({ sinceCraft = Stall.IDLE_TICKS - 1 }))).toBe(nil)
		expect(Stall.reason(facts({ sinceCraft = Stall.IDLE_TICKS }))).toBe("noInput")
	end)

	it("says what a machine needs when it only passes other things through", function()
		local passing = facts({ sinceCraft = Stall.PASSING_TICKS, sincePass = 3 })
		expect(Stall.reason(passing)).toBe("needsItem")
		expect(Stall.reason(facts({ sinceCraft = Stall.PASSING_TICKS - 1, sincePass = 3 }))).toBe("noInput")
		expect(Stall.reason(facts({ sinceCraft = 500, sincePass = Stall.PASSING_TICKS }))).toBe("noInput")
	end)

	it("says when a machine holds the wrong item", function()
		expect(Stall.reason(facts({ status = "WrongItem", sinceCraft = 500 }))).toBe("wrongItem")
	end)

	it("leaves out everything but drills and machines", function()
		expect(Stall.reason(facts({ kind = "generator", status = "BlockedOutput" }))).toBe(nil)
		expect(Stall.reason(facts({ kind = "seller", sinceCraft = 500 }))).toBe(nil)
	end)
end)
