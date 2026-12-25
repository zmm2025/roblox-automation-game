--!strict

local Quests = require("../../../src/shared/content/Quests")
local Steps = require("../../../src/client/guide/Steps")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- How things stand for a player who has just joined, but for what's in `changes`: `forgeSpot` is "none" there for nil.
local function state(changes: { [string]: any }): Steps.State
	local made: any = {
		goal = { kind = "sell", item = "sunstone_ore", count = 5 },
		left = 5,
		progress = 0,
		bag = 0,
		bagSize = 10,
		cash = 0,
		forgeSpot = "belt",
		isHome = true,
		standing = 1,
		isBuilding = false,
		drills = 0,
		forges = 0,
		ore = "none",
		bars = "none",
		raw = false,
		fed = false,
		joined = false,
		loose = 0,
		joinable = true,
		idle = 0,
		lower = 0,
		crafters = 0,
		lifts = 0,
		generators = 0,
	}
	for key, value in changes do
		made[key] = value
	end
	if made.drillPrice == false then
		made.drillPrice = nil
	end
	if made.forgeSpot == "none" then
		made.forgeSpot = nil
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

	it("sends the player home from another floor by layer 1's button, and from elsewhere by the Home button", function()
		local away: any = state({ isHome = false, standing = 2 })
		local _, step = Steps.current({ "mine" }, away)
		expect((step :: Steps.Step).id).toBe("go_home")
		expect((step :: Steps.Step).anchor).toBe("floor1")
		expect((step :: Steps.Step).target).toBe("core")
		-- On the Top Level, a public ledge or another player's plot.
		away.standing = nil
		_, step = Steps.current({ "mine" }, away)
		expect((step :: Steps.Step).id).toBe("go_home")
		expect((step :: Steps.Step).anchor).toBe(Steps.HOME)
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

	-- After a Recore the goal counts any sale, and a floor built again with its Forges sells no ore at all: "Watch it
	-- sell" stayed up for good, with the count at 0.
	it("mines when nothing on the floor sells ore, once ore sold by hand counts", function()
		local goal = { kind = "sell", item = "sunstone_ore", count = 6 }
		local rebuilt = { goal = goal, left = 6, drills = 3, ore = "whole", bars = "whole" }
		expect(idOf(STEPS, second(rebuilt))).toBe("mine_ore")
		rebuilt.bag = 6
		expect(idOf(STEPS, second(rebuilt))).toBe("first_sale")
		rebuilt.isHome = false
		expect(idOf(STEPS, second(rebuilt))).toBe("go_home")
		rebuilt.isHome = true
		rebuilt.raw = true
		expect(idOf(STEPS, second(rebuilt))).toBe("watch")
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

	-- A Forge beside the line, belted to the Core: the guide went on saying to belt it to the Core, and pointed nowhere.
	it("asks for ore for a Forge that has none, once its way out is done", function()
		local base = { goal = BARS, drills = 1, forges = 1, ore = "whole", bars = "broken", joined = true } :: any
		base.feedable, base.forgeSpot, base.cash, base.drillPrice = true, "none", 100, 10
		local _, step = Steps.current(STEPS, state(base))
		expect((step :: Steps.Step).id).toBe("feed_forge")
		expect((step :: Steps.Step).target).toBe("hungryForge")
		expect((step :: Steps.Step).pick).toBe("belt")
		base.fed = true
		expect(idOf(STEPS, base)).toBe("join_forge")
		-- With no way for a Belt into it, another Forge on the ore's way does, or else another Drill.
		base.fed, base.feedable = false, false
		expect(idOf(STEPS, base)).toBe("place_drill")
		base.forgeSpot = "belt"
		expect(idOf(STEPS, base)).toBe("place_forge")
	end)

	it("goes back to a Drill, or its belt, when the line has been taken away", function()
		local base = { goal = BARS, cash = 100, drillPrice = 10, forgePrice = 40, forgeSpot = "none" }
		expect(idOf(STEPS, base)).toBe("place_drill")
		base.cash = 4
		expect(idOf(STEPS, base)).toBe("save_drill")
		base.cash, base.drills, base.ore = 100, 1, "broken"
		expect(idOf(STEPS, base)).toBe("draw_belt")
		-- With a Forge but no Drill, too.
		base.drills, base.ore, base.forges, base.bars, base.joined = 0, "none", 1, "broken", true
		expect(idOf(STEPS, base)).toBe("place_drill")
	end)

	it("asks for a new Drill's line for a second Forge when every line has one", function()
		local goal = { kind = "have", id = "forge", count = 2 }
		local base =
			{ goal = goal, drills = 4, forges = 1, bars = "whole", cash = 100, forgePrice = 40, forgeSpot = "none" }
		base.drillPrice = 18
		local _, step = Steps.current({ "forge" }, state(base))
		expect((step :: Steps.Step).id).toBe("place_drill")
		expect((step :: Steps.Step).pick).toBe("drill")
		expect((step :: Steps.Step).target).toBe("drillSpot")
		base.cash = 17
		expect(idOf({ "forge" }, base)).toBe("save_drill")
		-- The new Drill, or one there was already, is joined up before anything else is bought.
		base.loose = 1
		_, step = Steps.current({ "forge" }, state(base))
		expect((step :: Steps.Step).id).toBe("draw_belt")
		expect((step :: Steps.Step).target).toBe("ownPath")
		-- And its Belt is a place for the Forge.
		base.loose, base.forgeSpot, base.cash = 0, "belt", 100
		expect(idOf({ "forge" }, base)).toBe("place_forge")
		-- With no rock free, there is only the Forge to ask for.
		base.forgeSpot, base.drillPrice = "none", nil :: any
		_, step = Steps.current({ "forge" }, state(base))
		expect((step :: Steps.Step).id).toBe("place_part")
		expect((step :: Steps.Step).pick).toBe("forge")
		expect((step :: Steps.Step).target).toBe(nil)
	end)

	-- It said to place a Forge on the Belt, with no Belt and no arrow.
	it("asks for a Drill first with none at all, for a second Forge too", function()
		local goal = { kind = "have", id = "forge", count = 2 }
		local base = { goal = goal, cash = 100, drillPrice = 10, forgePrice = 40, forgeSpot = "none" }
		expect(idOf({ "forge" }, base)).toBe("place_drill")
		base.cash = 4
		expect(idOf({ "forge" }, base)).toBe("save_drill")
	end)

	it("puts a Forge in front of a Drill that has no Belt", function()
		local base = { goal = BARS, drills = 1, loose = 1, ore = "broken", cash = 100, forgePrice = 40 } :: any
		base.forgeSpot = "drill"
		local _, step = Steps.current(STEPS, state(base))
		expect((step :: Steps.Step).id).toBe("place_forge_drill")
		expect((step :: Steps.Step).target).toBe("forgeSpot")
	end)

	-- It said "Watch it sell", or nothing, while nothing sold.
	it("names what is paused, or what isn't to be on the line, when the line is all there", function()
		for line, id in { paused = "resume_part", clash = "clash_part" } do
			-- There may be both at once, on two lines.
			local base = { goal = BARS, drills = 2, forges = 1, ore = line, bars = line, fed = true } :: any
			base.paused, base.clash = "drill", "forge"
			local _, step = Steps.current(STEPS, state(base))
			expect((step :: Steps.Step).id).toBe(id)
			expect((step :: Steps.Step).target).toBe(line)
			expect((step :: Steps.Step).part).toBe(base[line])
			expect(idOf({ "drill", "belt", "watch" }, { drills = 1, ore = line })).toBe(id)
		end
	end)

	it("has a machine with no way out turned round before a Belt is asked for", function()
		local base = { goal = BARS, drills = 1, forges = 1, ore = "broken", bars = "broken", loose = 1 } :: any
		base.forgeTurn, base.drillTurn = "forge", "drill"
		local _, step = Steps.current(STEPS, state(base))
		expect((step :: Steps.Step).id).toBe("turn_part")
		expect((step :: Steps.Step).target).toBe("forgeTurn")
		expect((step :: Steps.Step).part).toBe("forge")
		expect((step :: Steps.Step).pick).toBe(nil)
		_, step = Steps.current({ "belt" }, state(base))
		expect((step :: Steps.Step).target).toBe("drillTurn")
		expect((step :: Steps.Step).part).toBe("drill")
		-- A Forge that is joined to the Core and gets nothing from a Drill like that.
		base.joined, base.forgeTurn, base.forgeSpot = true, nil, "none"
		base.drillPrice, base.cash = 10, 100
		_, step = Steps.current(STEPS, state(base))
		expect((step :: Steps.Step).target).toBe("drillTurn")
	end)

	it("mines for the Forge's price first", function()
		expect(idOf(STEPS, { goal = BARS, drills = 1, ore = "whole", cash = 10, forgePrice = 60 })).toBe("save_forge")
	end)

	it("keeps asking for Forges until a have goal has enough", function()
		local goal = { kind = "have", id = "forge", count = 2 }
		expect(idOf({ "forge" }, { goal = goal, drills = 2, bars = "whole", forges = 1, cash = 100, forgePrice = 60 })).toBe(
			"place_forge"
		)
		expect(idOf({ "forge" }, { goal = goal, drills = 2, bars = "whole", forges = 2, cash = 100, forgePrice = 60 })).toBe(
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
		-- As for a goal of so many Forges: with its place marked, and a Drill first if there are none.
		local base = { goal = GOAL, lower = 0, drills = 2, forges = 1, bars = "whole", cash = 100, forgePrice = 40 }
		local _, step = Steps.current({ "upgrade" }, state(base))
		expect((step :: Steps.Step).id).toBe("place_forge")
		expect((step :: Steps.Step).pick).toBe("forge")
		expect((step :: Steps.Step).target).toBe("forgeSpot")
		base.drills = 0
		expect(idOf({ "upgrade" }, base)).toBe("place_drill")
		-- Any other building goes wherever the player likes.
		_, step =
			Steps.current({ "upgrade" }, state({ goal = { kind = "have", id = "generator", count = 5, tier = 2 } }))
		expect((step :: Steps.Step).id).toBe("place_part")
		expect((step :: Steps.Step).pick).toBe("generator")
	end)

	-- It said "Upgrade a Forge" with no cash at all, and the server refused.
	it("mines for the price first", function()
		local base = { goal = GOAL, lower = 1, partFloor = 1, cash = 99, upgradePrice = 100 }
		local _, step = Steps.current({ "upgrade" }, state(base))
		expect((step :: Steps.Step).id).toBe("save_upgrade")
		expect((step :: Steps.Step).part).toBe("forge")
		expect((step :: Steps.Step).target).toBe("ore")
		base.cash = 100
		expect(idOf({ "upgrade" }, base)).toBe("upgrade_part")
		-- The same for one more Forge.
		local more = { goal = GOAL, lower = 0, drills = 1, forges = 1, bars = "whole", cash = 39, forgePrice = 40 }
		expect(idOf({ "upgrade" }, more)).toBe("save_forge")
		-- There is no Sunstone to mine by the Generators, on layer 4.
		local deep = { kind = "have", id = "generator", count = 5, tier = 2 }
		local there = { goal = deep, lower = 1, partFloor = 4, standing = 4, isHome = false, upgradePrice = 100 }
		expect(idOf({ "upgrade" }, there)).toBe("upgrade_part")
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

	-- On the Top Level, a public ledge or another player's plot, the button of the layer at that depth does nothing.
	it("sends the player home first from outside their own mine, whichever layer it is", function()
		local goal = { kind = "have", id = "generator", count = 5, tier = 2 }
		local upgrade: any = state({ goal = goal, lower = 3, partFloor = 4, isHome = false })
		local floor: any = state({ itemFloor = 1, isHome = false })
		for name, away in { upgrade = upgrade, floor = floor } :: { [string]: any } do
			away.standing = nil
			local _, step = Steps.current({ name }, away)
			expect((step :: Steps.Step).id).toBe("go_home")
			expect((step :: Steps.Step).anchor).toBe(Steps.HOME)
			-- Back in the mine, on a layer that isn't the one.
			away.standing = 2
			_, step = Steps.current({ name }, away)
			expect((step :: Steps.Step).anchor).toBe(if name == "floor" then "floor1" else "floor4")
		end
	end)

	it("leaves the Geode Cracker to Leads", function()
		local name, step = Steps.current({ "cracker" }, state({}))
		expect(name).toBe("cracker")
		expect(step).toBe(nil)
	end)
end)

describe("a quest on layer 1 that only takes time", function()
	local WAITS = { 4, 5, 7, 9 }

	local function idFor(number: number, changes: { [string]: any }): string?
		local quest = Quests[1][number]
		local made = { goal = quest.goal, left = 10, cash = 100, drillPrice = 10, forgePrice = 40 }
		for key, value in changes do
			made[key] = value
		end
		return idOf(quest.steps :: any, made)
	end

	it("says nothing while its line runs", function()
		for _, number in WAITS do
			expect(idFor(number, { drills = 2, forges = 1, ore = "whole", bars = "whole", fed = true })).toBe(nil)
			-- One of the lines is enough, but for the quest that counts Drills.
			local said = if number == 5 then "draw_belt" else nil
			expect(idFor(number, { drills = 3, forges = 1, ore = "whole", bars = "whole", loose = 1 })).toBe(said)
		end
	end)

	it("asks for what has gone", function()
		for _, number in WAITS do
			expect(idFor(number, { forges = 1, bars = "broken", joined = true })).toBe("place_drill")
		end
		for _, number in { 4, 7, 9 } do
			local line = { drills = 1, ore = "whole", raw = true } :: { [string]: any }
			expect(idFor(number, line)).toBe("place_forge")
			line.forges, line.bars, line.fed = 1, "broken", true
			expect(idFor(number, line)).toBe("join_forge")
			expect(idFor(number, { drills = 1, ore = "broken", forgeSpot = "none" })).toBe("draw_belt")
		end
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

describe("a goal of so many Drills", function()
	local GOAL = { kind = "have", id = "drill", count = 4 }

	local function idFor(changes: { [string]: any }): string?
		local all: { [string]: any } = { goal = GOAL, left = 3, cash = 100, drillPrice = 11, drills = 1 }
		for key, value in changes do
			all[key] = value
		end
		return idOf({ "join", "drill" }, all)
	end

	it("leaves the player to it, until none has come for a while", function()
		expect(idFor({ idle = 0 })).toBe(nil)
		expect(idFor({ idle = Steps.QUIET_SECONDS - 1 })).toBe(nil)
		expect(idFor({ idle = Steps.QUIET_SECONDS })).toBe("place_drill")
		expect(idFor({ idle = Steps.QUIET_SECONDS, cash = 5 })).toBe("save_drill")
	end)

	it("asks at once with no Drill at all", function()
		expect(idFor({ drills = 0, left = 4, idle = 0 })).toBe("place_drill")
	end)

	it("says to belt up a Drill that is joined to nothing, before another one", function()
		expect(idFor({ loose = 1, idle = 0 })).toBe("draw_belt")
		expect(idFor({ loose = 1, idle = 60 })).toBe("draw_belt")
		expect(idFor({ loose = 1, idle = 0, drillTurn = "drill" })).toBe("turn_part")
	end)

	it("never waits for a Belt that has no way, or for a rock when none is free", function()
		expect(idFor({ loose = 1, joinable = false, idle = 60 })).toBe("place_drill")
		expect(idFor({ drillPrice = false, idle = 60 })).toBe(nil)
	end)

	it("has the last Drill belted up in the quest after", function()
		local steps = (Quests[1][6] :: any).steps
		local goal = { kind = "have", id = "forge", count = 2 }
		local base = {
			goal = goal,
			drills = 4,
			forges = 1,
			ore = "whole",
			bars = "whole",
			fed = true,
			forgePrice = 40,
			cash = 100,
		}
		base = table.clone(base) :: any
		expect(idOf(steps, base)).toBe("place_forge");
		(base :: any).loose = 1
		expect(idOf(steps, base)).toBe("draw_belt")
	end)
end)
