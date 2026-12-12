--!strict

local Leads = require("../../../src/client/guide/Leads")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- A player on layer 2 who has just been asked for gems, but for what's in `changes`.
local function state(changes: { [string]: any }): Leads.GemState
	local made: any = {
		isBuilding = false,
		hasGeodes = true,
		geodeLayer = 2,
		crackers = 0,
		geodeDrills = 0,
		line = "none",
		gems = 0,
		left = 8,
		bagFull = false,
	}
	for key, value in changes do
		made[key] = value
	end
	return made
end

local function lead(changes: { [string]: any }): (string?, string?, string?)
	local step = Leads.gem(state(changes))
	if step == nil then
		return nil, nil, nil
	end
	return step.id, step.target, step.anchor
end

describe("a gem quest", function()
	it("starts at the nearest Geode rock", function()
		expect({ lead({}) } :: { any }).toEqual({ "mine_geode", "geode" })
	end)

	it("asks to leave build mode to mine one", function()
		expect({ lead({ isBuilding = true }) } :: { any }).toEqual({ "leave_build_geode", nil, "done" } :: { any })
	end)

	it("sends a player on a floor without Geodes to one that has them", function()
		expect({ lead({ hasGeodes = false, geodeLayer = 2 }) } :: { any }).toEqual(
			{ "find_geodes", nil, "floor2" } :: { any }
		)
	end)

	it("asks for a Drill on a Geode and a belt once a Cracker is built", function()
		expect({ lead({ crackers = 1 }) } :: { any }).toEqual({ "geode_line", "geodeSpot" })
		expect({ lead({ crackers = 1, geodeDrills = 1, line = "broken" }) } :: { any }).toEqual({
			"geode_line",
			"cracker",
		})
		-- In build mode too: that is where it's done.
		expect({ lead({ crackers = 1, isBuilding = true }) } :: { any }).toEqual({ "geode_line", "geodeSpot" })
	end)

	it("goes quiet once Geodes go through a Cracker to be sold", function()
		expect((lead({ crackers = 1, geodeDrills = 1, line = "whole" }))).toBe(nil)
	end)

	it("goes to sell the gems in the bag", function()
		expect((lead({ gems = 3 }))).toBe("mine_geode")
		expect({ lead({ gems = 8 }) } :: { any }).toEqual({ "sell_gems", "core" })
		expect({ lead({ gems = 2, left = 2 }) } :: { any }).toEqual({ "sell_gems", "core" })
		expect({ lead({ gems = 1, bagFull = true, crackers = 1, line = "whole" }) } :: { any }).toEqual({
			"sell_gems",
			"core",
		})
	end)
end)
