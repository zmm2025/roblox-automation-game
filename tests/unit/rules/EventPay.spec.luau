--!strict

local EventPay = require("../../../src/shared/rules/EventPay")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local HERE = { a = 1, b = 2, c = 3 }

local function ending(changes: { [string]: any }): EventPay.Ending<string>
	local made: any = { kind = "giantGeode", cracked = false, sparks = 5, present = HERE, takers = {}, prized = {} }
	for key, value in changes do
		made[key] = value
	end
	return made
end

local function count(paid: { [string]: EventPay.Pay }): number
	local n = 0
	for _ in paid do
		n += 1
	end
	return n
end

describe("EventPay.atEnd", function()
	it("pays nobody again who got the Giant Geode's prize", function()
		local paid =
			EventPay.atEnd(ending({ cracked = true, takers = { a = true, b = true }, prized = { a = true, b = true } }))
		expect(count(paid)).toBe(0)
	end)

	it("pays a taker who missed the prize, as taking part rather than another crack", function()
		local paid = EventPay.atEnd(ending({ cracked = true, takers = { a = true, b = true }, prized = { a = true } }))
		expect(count(paid)).toBe(1)
		expect(paid.b.sparks).toBe(5)
		expect(paid.b.escaped).toBe(false)
	end)

	it("says the Giant Geode got away when it ran out uncracked", function()
		local paid = EventPay.atEnd(ending({ takers = { a = true, c = true } }))
		expect(count(paid)).toBe(2)
		expect(paid.a.escaped).toBe(true)
		expect(paid.c.escaped).toBe(true)
		expect(paid.b).toBe(nil)
	end)

	it("sends nothing when there is nothing to give", function()
		expect(count(EventPay.atEnd(ending({ sparks = 0, takers = { a = true } })))).toBe(0)
	end)

	it("pays everyone here for Gold Rush and Overdrive, and only takers for a Meteor Shower", function()
		expect(count(EventPay.atEnd(ending({ kind = "goldRush" })))).toBe(3)
		expect(count(EventPay.atEnd(ending({ kind = "overdrive" })))).toBe(3)
		local shower = EventPay.atEnd(ending({ kind = "meteorShower", takers = { c = true } }))
		expect(count(shower)).toBe(1)
		expect(shower.c.escaped).toBe(false)
	end)

	it("leaves out a taker who has gone", function()
		expect(count(EventPay.atEnd(ending({ kind = "meteorShower", takers = { z = true } })))).toBe(0)
	end)
end)
