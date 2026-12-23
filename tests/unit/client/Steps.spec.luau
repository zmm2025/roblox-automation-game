--!strict

local Steps = require("../../../src/client/guide/Steps")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- How things stand for a player who has just joined, but for what's in `changes`.
local function state(changes: { [string]: any }): Steps.State
	local made: any = {
		goal = { kind = "sell", item = "sunstone_ore", count = 5 },
		left = 5,
		progress = 0,
		bag = 0,
		bagSize = 10,
		cash = 0,
		forgeSpot = true,
		isHome = true,
		standing = 1,
		isBuilding = false,
		drills = 0,
		forges = 0,
		ore = "none",
		bars = "none",
		lower = 0,
		crafters = 0,
		lifts = 0,
		generators = 0,
	}
	for key, value in changes do
		made[key] = value
	end
	return made
end

-- The step a quest with these steps shows now, by id.
local function idOf(steps: { string }, changes: { [string]: any }): string?
	local _, step = Steps.current(steps, state(changes))
	return if step then step.id else nil
end

local BELT_GOAL = { kind = "sell", item = "sunstone_ore", count = 20, by = "belt" }

describe("the first quest", function()
	it("starts at the ore", function()
		local name, step = Steps.current({ "mine" }, state({}))
		expect(name).toBe("mine")
		expect((step :: Steps.Step).id).toBe("mine_ore")
		expect((step :: Steps.Step).target).toBe("ore")
	end)

	it("goes to the Core with enough ore for the quest, or a full backpack", function()
		expect(idOf({ "mine" }, { bag = 4 })).toBe("mine_ore")
		expect(idOf({ "mine" }, { bag = 5 })).toBe("first_sale")
		expect(idOf({ "mine" }, { left = 2, bag = 2 })).toBe("first_sale")
		expect(idOf({ "mine" }, { left = 50, bag = 10 })).toBe("first_sale")
	end)

	it("closes Build before mining", function()
		local _, step = Steps.current({ "mine" }, state({ isBuilding = true }))
		expect((step :: Steps.Step).id).toBe("leave_build")
		expect((step :: Steps.Step).anchor).toBe("done")
		expect((step :: Steps.Step).target).toBe(nil)
	end)

	it("sends the player home from another floor, at the Core", function()
		local _, step = Steps.current({ "mine" }, state({ isHome = false, standing = 2 }))
		expect((step :: Steps.Step).id).toBe("go_home")
		expect((step :: Steps.Step).target).toBe("core")
	end)
end)

describe("the second quest", function()
	local STEPS = { "drill", "belt", "watch" }
	local function second(changes: { [string]: any }): { [string]: any }
		local made: { [string]: any } = { goal = BELT_GOAL, left = 20, drillPrice = 10, cash = 10 }
		for key, value in changes do
			made[key] = value
		end
		return made
	end

	it("asks for a Drill in hand, then on a rock", function()
		local _, step = Steps.current(STEPS, state(second({})))
		expect((step :: Steps.Step).id).toBe("place_drill")
		expect((step :: Steps.Step).pick).toBe("drill")
		expect((step :: Steps.Step).target).toBe("drillSpot")
		_, step = Steps.current(STEPS, state(second({ isBuilding = true, part = "drill" })))
		expect((step :: Steps.Step).pick).toBe(nil)
		expect((step :: Steps.Step).target).toBe("drillSpot")
	end)

	it("mines for the Drill's price first", function()
		expect(idOf(STEPS, second({ cash = 4 }))).toBe("save_drill")
	end)

	it("then a belt, then watching it sell", function()
		expect(idOf(STEPS, second({ drills = 1, ore = "broken" }))).toBe("draw_belt")
		expect(idOf(STEPS, second({ drills = 1, ore = "whole" }))).toBe("watch")
	end)

	it("doesn't send the player to sell by hand: hand sales don't count", function()
		expect(idOf(STEPS, second({ drills = 1, ore = "whole", bag = 10 }))).toBe("watch")
	end)

	it("skips ahead when things are done out of order", function()
		expect(idOf(STEPS, second({ drills = 2, ore = "whole" }))).toBe("watch")
	end)

	it("has the watch step point at nothing", function()
		local _, step = Steps.current(STEPS, state(second({ drills = 1, ore = "whole" })))
		expect((step :: Steps.Step).target).toBe(nil)
	end)
end)

describe("forges", function()
	local STEPS = { "forge", "watch" }
	local BARS = { kind = "sell", item = "sunstone_bar", count = 10 }

	it("asks for a Forge on the belt, then for its bars to reach the Core", function()
		local base = { goal = BARS, drills = 1, ore = "whole", cash = 100, forgePrice = 60 }
		local _, step = Steps.current(STEPS, state(base))
		expect((step :: Steps.Step).id).toBe("place_forge")
		expect((step :: Steps.Step).target).toBe("forgeSpot")
		base.bars = "broken"
		expect(idOf(STEPS, base)).toBe("join_forge")
		base.bars = "whole"
		expect(idOf(STEPS, base)).toBe("watch")
	end)

	it("mines for the Forge's price first", function()
		expect(idOf(STEPS, { goal = BARS, drills = 1, ore = "whole", cash = 10, forgePrice = 60 })).toBe("save_forge")
	end)

	it("keeps asking for Forges until a have goal has enough", function()
		local goal = { kind = "have", id = "forge", count = 2 }
		expect(idOf({ "forge" }, { goal = goal, bars = "whole", forges = 1, cash = 100, forgePrice = 60 })).toBe(
			"place_forge"
		)
		expect(idOf({ "forge" }, { goal = goal, bars = "whole", forges = 2, cash = 100, forgePrice = 60 })).toBe(
			"place_forge"
		)
	end)
end)

describe("upgrading", function()
	local GOAL = { kind = "have", id = "forge", count = 2, tier = 2 }

	it("points at a building below the Level", function()
		local _, step = Steps.current({ "upgrade" }, state({ goal = GOAL, lower = 2 }))
		expect((step :: Steps.Step).id).toBe("upgrade_part")
		expect((step :: Steps.Step).target).toBe("upgrade")
		expect((step :: Steps.Step).part).toBe("forge")
	end)

	it("asks for another when all are at the Level", function()
		local _, step = Steps.current({ "upgrade" }, state({ goal = GOAL, lower = 0 }))
		expect((step :: Steps.Step).id).toBe("place_part")
		expect((step :: Steps.Step).pick).toBe("forge")
	end)

	it("sends the player home for a Forge, from another floor", function()
		local _, step = Steps.current({ "upgrade" }, state({ goal = GOAL, lower = 2, partFloor = 1, isHome = false }))
		expect((step :: Steps.Step).id).toBe("go_home")
	end)

	-- Layers 4 and 6 ask for Generators at a Level, and those are on layer 4.
	it("sends the player to the floor of what to upgrade, at its button, and points at it there", function()
		local goal = { kind = "have", id = "generator", count = 5, tier = 2 }
		local away = { goal = goal, lower = 3, partFloor = 4, isHome = true, standing = 1 }
		local _, step = Steps.current({ "upgrade" }, state(away))
		expect((step :: Steps.Step).id).toBe("go_part")
		expect((step :: Steps.Step).anchor).toBe("floor4")
		expect((step :: Steps.Step).target).toBe(nil)

		local there = { goal = goal, lower = 3, partFloor = 4, isHome = false, standing = 4 }
		_, step = Steps.current({ "upgrade" }, state(there))
		expect((step :: Steps.Step).id).toBe("upgrade_part")
		expect((step :: Steps.Step).target).toBe("upgrade")
		expect((step :: Steps.Step).part).toBe("generator")
	end)
end)

describe("deeper steps", function()
	it("asks for a Crafter, then to feed it, until something is made", function()
		local goal = { kind = "sell", item = "sun_prism", count = 60 }
		expect(idOf({ "crafter" }, { goal = goal })).toBe("place_crafter")
		local _, step = Steps.current({ "crafter" }, state({ goal = goal, crafters = 1 }))
		expect((step :: Steps.Step).id).toBe("feed_crafter")
		expect((step :: Steps.Step).target).toBe("crafter")
		expect(idOf({ "crafter" }, { goal = goal, crafters = 1, progress = 1 })).toBe(nil)
	end)

	it("asks for a Lift and a Generator until there is one", function()
		expect(idOf({ "lift" }, {})).toBe("place_lift")
		expect(idOf({ "lift" }, { lifts = 1 })).toBe(nil)
		expect(idOf({ "generator" }, {})).toBe("place_generator")
		expect(idOf({ "generator" }, { generators = 1 })).toBe(nil)
	end)

	it("sends the player to the layer that makes the item, at its button", function()
		local _, step = Steps.current({ "floor" }, state({ itemFloor = 1, standing = 2 }))
		expect((step :: Steps.Step).id).toBe("go_floor")
		expect((step :: Steps.Step).anchor).toBe("floor1")
		expect((step :: Steps.Step).target).toBe(nil)
		expect(idOf({ "floor" }, { itemFloor = 1, standing = 1 })).toBe(nil)
		expect(idOf({ "floor" }, { standing = 2 })).toBe(nil)
	end)

	it("leaves the Geode Cracker to Leads", function()
		local name, step = Steps.current({ "cracker" }, state({}))
		expect(name).toBe("cracker")
		expect(step).toBe(nil)
	end)
end)

describe("a quest with no steps", function()
	it("shows nothing", function()
		local name, step = Steps.current(nil, state({}))
		expect(name).toBe(nil)
		expect(step).toBe(nil)
		name, step = Steps.current({}, state({}))
		expect(step).toBe(nil)
	end)
end)
