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

describe("an event's share of a sale", function()
	local Lookup = require("../../../src/shared/rules/Lookup")
	local PLAIN = Lookup.PLAIN

	it("is all of it when everything sold came from the event", function()
		local counts = { sunstone_ore = { [PLAIN] = 8 } }
		expect(EventPay.share(64, counts, counts)).toBe(64)
	end)

	it("is the event's part by value, in whole dollars", function()
		local meteor = { sunstone_ore = { [PLAIN] = 3 } }
		local sold = { sunstone_ore = { [PLAIN] = 3 }, sunstone_bar = { [PLAIN] = 1 } }
		-- 6 of 14 worth came from the meteor.
		expect(EventPay.share(100, meteor, sold)).toBe(42)
	end)

	it("is nothing when nothing came from the event, or nothing was paid", function()
		local sold = { sunstone_ore = { [PLAIN] = 3 } }
		expect(EventPay.share(100, {}, sold)).toBe(0)
		expect(EventPay.share(0, sold, sold)).toBe(0)
	end)

	it("is never more than the sale", function()
		local sold = { sunstone_ore = { [PLAIN] = 1 } }
		expect(EventPay.share(10, { sunstone_ore = { [PLAIN] = 5 } }, sold)).toBe(10)
	end)
end)
