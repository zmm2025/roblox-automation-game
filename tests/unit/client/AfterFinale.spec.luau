--!strict

local Content = require("../../../src/shared/content/Content")
local StarBeacon = require("../../../src/shared/content/StarBeacon")
local Strings = require("../../../src/shared/content/Strings")
local harness = require("../../harness")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

local AfterFinale = place.load("src/client/play/AfterFinale")
local Wording = place.load("src/client/ui/Wording")

local LAST = #Content.quests
local QUESTS = #Content.quests[LAST]

-- The card for a player who has claimed the last quest there is.
local function card(beacon: number, shards: number, ready: boolean?): any
	return AfterFinale.order(LAST, QUESTS + 1, { beacon = beacon, ready = ready ~= false, count = 1 }, shards)
end

describe("the quest card after the finale", function()
	-- It went for good, and nothing said what to do next.
	it("offers a Recore for the Star Beacon, with what it pays", function()
		for beacon = 1, #StarBeacon - 1 do
			local order = card(beacon, 12)
			expect(order.recore).toBe(true)
			expect(order.recoreFor).toBe("beacon")
			expect(order.shards).toBe(12)
			expect(order.nextLayer).toBe(nil)
			expect(Wording.recoreTitle(order)).toBe(Strings.orders.recoreBeacon)
			-- It raises it whatever it pays.
			expect(card(beacon, 0).recoreFor).toBe("beacon")
		end
	end)

	it("offers only the Core Shards once the Beacon is at its top level, and nothing when there are none", function()
		local order = card(#StarBeacon, 3)
		expect(order.recoreFor).toBe("shards")
		expect(Wording.recoreTitle(order)).toBe(Strings.orders.recoreShards)
		expect(card(#StarBeacon, 0)).toBe(nil)
	end)

	it("offers nothing that can't be done yet", function()
		expect(card(1, 12, false)).toBe(nil)
	end)

	it("leaves every other quest and the way down alone", function()
		local recore = { beacon = 2, ready = true, count = 2 }
		for layer, quests in Content.quests do
			for quest = 1, #quests do
				expect(AfterFinale.order(layer, quest, recore, 12)).toBe(nil)
			end
			if layer < LAST then
				expect(AfterFinale.order(layer, #quests + 1, recore, 12)).toBe(nil)
			end
		end
		expect(Wording.recoreTitle({ nextLayer = 5 })).toBe("Recore to reach Layer 5")
	end)
end)
