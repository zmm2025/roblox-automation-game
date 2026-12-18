--!strict

local Leads = require("../../../src/client/guide/Leads")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- A player on layer 2 who has just been asked for gems, with the Geode Cracker unlocked and Cash to spare, but for
-- what's in `changes`.
local function state(changes: { [string]: any }): Leads.GemState
	local made: any = {
		isBuilding = false,
		hasGeodes = true,
		geodeLayer = 2,
		crackerOpen = true,
		crackers = 0,
		geodeDrills = 0,
		line = "none",
		cash = 20_000,
		drillPrice = 3_400,
		crackerPrice = 6_000,
		crackerSpot = true,
		crackerPath = true,
		gems = 0,
		left = 8,
		bagFull = false,
		cracked = false,
	}
	for key, value in changes do
		made[key] = value
	end
	return made
end

local function lead(changes: { [string]: any }, held: string?): (string?, string?, string?)
	local step = Leads.gem(state(changes), held)
	if step == nil then
		return nil, nil, nil
	end
	return step.id, step.target, step.anchor
end

local function stepOf(changes: { [string]: any }, held: string?): any
	return Leads.gem(state(changes), held)
end

describe("a gem quest with the Geode Cracker unlocked", function()
	it("starts with a Drill on a Geode rock, marked", function()
		local step = stepOf({})
		expect(step.id).toBe("gem_drill")
		expect(step.target).toBe("geodeSpot")
		expect(step.pick).toBe("drill")
		expect(step.patient).toBe(false)
		-- Already in hand.
		expect(stepOf({}, "drill").pick).toBe(nil)
	end)

	it("then a Geode Cracker on its line, with the spot marked", function()
		local step = stepOf({ geodeDrills = 1, line = "broken" })
		expect(step.id).toBe("gem_cracker")
		expect(step.target).toBe("crackerSpot")
		expect(step.pick).toBe("cracker")
	end)

	it("then a belt from the Cracker to the Core", function()
		local step = stepOf({ geodeDrills = 1, crackers = 1, line = "cracked" })
		expect(step.id).toBe("gem_join")
		expect(step.target).toBe("crackerPath")
		-- With no way to show, the place where it stops.
		expect({ lead({ geodeDrills = 1, crackers = 1, line = "cracked", crackerPath = false }) } :: { any }).toEqual({
			"gem_join",
			"cracker",
		})
	end)

	it("joins Geodes up to a Cracker already built rather than ask for another", function()
		expect({ lead({ geodeDrills = 2, crackers = 1, line = "broken" }) } :: { any }).toEqual({
			"geode_line",
			"cracker",
		})
	end)

	it("never sends the player to hit Geodes by hand", function()
		for _, changes in
			{
				{},
				{ isBuilding = true },
				{ cash = 0 },
				{ geodeDrills = 1, line = "broken" },
				{ geodeDrills = 1, line = "broken", cash = 4_000 },
				{ geodeDrills = 1, line = "broken", crackerSpot = false },
				{ geodeDrills = 1, crackers = 1, line = "cracked" },
				{ gems = 3 },
			} :: { { [string]: any } }
		do
			local id = lead(changes)
			expect(id ~= "gem_by_hand" and id ~= "leave_build_geode").toBe(true)
		end
	end)

	it("suggests saving up when the next part costs more than they have", function()
		local step = stepOf({ cash = 1_000 })
		expect(step.id).toBe("gem_save")
		expect(step.patient).toBe(true)
		step = stepOf({ geodeDrills = 1, line = "broken", cash = 4_000 })
		expect(step.id).toBe("gem_save")
	end)

	it("says nothing it can't show a place for", function()
		expect((lead({ geodeDrills = 1, line = "broken", crackerSpot = false }))).toBe(nil)
	end)

	it("goes quiet once Geodes go through a Cracker to be sold", function()
		expect((lead({ crackers = 1, geodeDrills = 1, line = "whole" }))).toBe(nil)
	end)

	it("sends a player on a floor without Geodes to one that has them, as a suggestion", function()
		local step = stepOf({ hasGeodes = false, geodeLayer = 2 })
		expect(step.id).toBe("find_geodes")
		expect(step.anchor).toBe("floor2")
		expect(step.patient).toBe(true)
		-- Unless gems are already on their way from there.
		expect((lead({ hasGeodes = false, line = "whole" }))).toBe(nil)
	end)
end)

describe("a gem quest before the Geode Cracker", function()
	local early = { crackerOpen = false, crackerPrice = nil }

	it("says what hitting a Geode is for", function()
		expect({ lead(early) } :: { any }).toEqual({ "gem_by_hand", "geode" })
	end)

	it("doesn't stop someone building to send them mining", function()
		local changes = table.clone(early) :: any
		changes.isBuilding = true
		local step = stepOf(changes)
		expect(step.id).toBe("leave_build_geode")
		expect(step.patient).toBe(true)
	end)

	it("stops once they've cracked one and know how", function()
		local changes = table.clone(early) :: any
		changes.cracked = true
		expect((lead(changes))).toBe(nil)
	end)
end)

it("goes to sell the gems in the bag", function()
	expect((lead({ gems = 3, crackerOpen = false }))).toBe("gem_by_hand")
	expect({ lead({ gems = 8 }) } :: { any }).toEqual({ "sell_gems", "core" })
	expect({ lead({ gems = 2, left = 2 }) } :: { any }).toEqual({ "sell_gems", "core" })
	expect({ lead({ gems = 1, bagFull = true, crackers = 1, line = "whole" }) } :: { any }).toEqual({
		"sell_gems",
		"core",
	})
end)
