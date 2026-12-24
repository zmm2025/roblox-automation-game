--!strict

local Content = require("../../../src/shared/content/Content")
local StarBeacon = require("../../../src/shared/content/StarBeacon")
local Strings = require("../../../src/shared/content/Strings")
local harness = require("../../harness")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

local QuestCard = place.load("src/client/play/QuestCard")
local Wording = place.load("src/client/ui/Wording")

local LAST = #Content.quests

-- A layer with this many of its quests claimed.
local function progress(layer: number, claimed: number, ready: number?): any
	return { layer = layer, quest = claimed + 1, sold = 0, count = 0, coreCharge = 1, met = false, ready = ready or 0 }
end

local function recore(beacon: number, ready: boolean?, count: number?): any
	return { beacon = beacon, ready = ready ~= false, count = count or 1 }
end

describe("the quest card after the finale", function()
	local done = progress(LAST, #Content.quests[LAST])

	-- It went for good, and nothing said what to do next.
	it("offers a Recore for the Star Beacon, with what it pays", function()
		for beacon = 1, #StarBeacon - 1 do
			local order = QuestCard.orderOf(done, recore(beacon), 12)
			expect(order.recore).toBe(true)
			expect(order.recoreFor).toBe("beacon")
			expect(order.shards).toBe(12)
			expect(Wording.recoreTitle(order)).toBe(Strings.orders.recoreBeacon)
			-- It raises it whatever it pays.
			expect(QuestCard.orderOf(done, recore(beacon), 0).recoreFor).toBe("beacon")
		end
	end)

	it("offers only the Core Shards once the Beacon is at its top level, and nothing when there are none", function()
		local order = QuestCard.orderOf(done, recore(#StarBeacon), 3)
		expect(order.recoreFor).toBe("shards")
		expect(Wording.recoreTitle(order)).toBe(Strings.orders.recoreShards)
		expect(QuestCard.orderOf(done, recore(#StarBeacon), 0)).toBe(nil)
	end)

	it("offers nothing that can't be done yet", function()
		expect(QuestCard.orderOf(done, recore(1, false), 12)).toBe(nil)
	end)

	it("goes back to the quests after the Recore", function()
		local order = QuestCard.orderOf(progress(1, 0), recore(2), 0)
		expect(order.recore).toBe(nil)
		expect(order.number).toBe(1)
	end)
end)

describe("the quest card between layers", function()
	it("still offers the way down, or the Recore that opens it", function()
		local down = QuestCard.orderOf(progress(1, #Content.quests[1], 2), recore(0, false, 0), 0)
		expect(down.ready).toBe(true)
		expect(down.nextLayer).toBe(2)
		local shut = QuestCard.orderOf(progress(4, #Content.quests[4]), recore(0, true, 0), 5)
		expect(shut.recore).toBe(true)
		expect(shut.recoreFor).toBe(nil)
		expect(Wording.recoreTitle(shut)).toBe("Recore to reach Layer 5")
	end)
end)
