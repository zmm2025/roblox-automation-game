--!strict

local Steps = require("../../../src/client/guide/Steps")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- How things stand for a player who has just joined, but for what's in `changes`.
local function state(changes: { [string]: any }): Steps.State
	local made: any = {
		layer = 1,
		quest = 1,
		left = 5,
		bag = 0,
		bagSize = 10,
		cash = 0,
		isHome = true,
		isBuilding = false,
		drills = 0,
		ore = "none",
		bars = "none",
		loose = 0,
		raw = 0,
		forgeSpot = true,
		beltPath = true,
	}
	for key, value in changes do
		made[key] = value
	end
	return made
end

local function idOf(changes: { [string]: any }): string?
	local step = Steps.next(state(changes))
	return if step then step.id else nil
end

-- With a drill that sells to the Core.
local function running(changes: { [string]: any }): { [string]: any }
	local made: { [string]: any } = { quest = 2, drills = 1, ore = "whole", drillPrice = 12 }
	for key, value in changes do
		made[key] = value
	end
	return made
end

describe("the opening", function()
	it("starts with the ore", function()
		local step = Steps.next(state({})) :: Steps.Step
		expect(step.id).toBe("mine_ore")
		expect(step.target).toBe("ore")
		expect(step.patient).toBe(false)
	end)

	it("goes to the Core with enough ore for the quest", function()
		expect(idOf({ bag = 4 })).toBe("mine_ore")
		expect(idOf({ bag = 5 })).toBe("first_sale")
		expect(idOf({ left = 2, bag = 2 })).toBe("first_sale")
	end)

	it("waits for the next quest with nothing left to sell", function()
		expect(idOf({ left = 0 })).toBe(nil)
	end)

	it("goes to the Core with a full backpack", function()
		expect(idOf({ left = 50, bag = 10 })).toBe("first_sale")
	end)

	it("then asks for the drill, and for it to be in hand", function()
		local step = Steps.next(state({ quest = 2, cash = 10, drillPrice = 10 })) :: Steps.Step
		expect(step.id).toBe("place_drill")
		expect(step.pick).toBe("drill")
		step =
			Steps.next(state({ quest = 2, cash = 10, drillPrice = 10, isBuilding = true, part = "drill" })) :: Steps.Step
		expect(step.pick).toBe(nil)
		expect(step.target).toBe("drillSpot")
	end)

	it("then for a belt", function()
		expect(idOf({ quest = 2, drills = 1, ore = "broken" })).toBe("draw_belt")
	end)

	it("then keeps quiet until the player stalls", function()
		local step = Steps.next(state(running({}))) :: Steps.Step
		expect(step.patient).toBe(true)
		step = Steps.next(state(running({ cash = 40, questSeconds = 120 }))) :: Steps.Step
		expect(step.id).toBe("second_drill")
		expect(step.patient).toBe(true)
		expect(step.once).toBe(true)
	end)

	it("then saves up for the forge, builds it, and joins it up", function()
		expect(idOf(running({ quest = 3, cash = 40, forgePrice = 80 }))).toBe("save_forge")
		expect(idOf(running({ quest = 3, cash = 80, forgePrice = 80 }))).toBe("place_forge")
		expect(idOf(running({ quest = 3, forgePrice = 80, bars = "broken" }))).toBe("join_forge")
	end)

	it("doesn't ask for a forge it can't show a place for", function()
		expect(idOf(running({ quest = 3, cash = 80, forgePrice = 80, forgeSpot = false }))).toBe(nil)
		expect(idOf(running({ quest = 3, cash = 40, forgePrice = 80, forgeSpot = false }))).toBe(nil)
	end)

	it("points at the shop once there's something to buy", function()
		local going = { quest = 4, bars = "whole", offer = "pickaxe_power", drills = 3 }
		local step = Steps.next(state(running(going))) :: Steps.Step
		expect(step.id).toBe("open_shop")
		expect(step.anchor).toBe("menu")
		step = Steps.next(state(running({
			quest = 4,
			bars = "whole",
			offer = "pickaxe_power",
			screen = "shop",
		}))) :: Steps.Step
		expect(step.anchor).toBe("buy_pickaxe_power")
	end)
end)

describe("a player who does things their own way", function()
	it("skips what is already done", function()
		-- Two drills and a belt by the time the first hint about them would show.
		expect(idOf(running({ drills = 2, quest = 3, bars = "whole", forgePrice = 80 }))).toBe(nil)
	end)

	it("isn't asked for a belt when the ore already goes through a forge", function()
		expect(idOf(running({ quest = 3, ore = "broken", bars = "whole", drills = 3 }))).toBe(nil)
	end)

	it("is sent back to mining when they can't pay for what's next", function()
		expect(idOf({ quest = 2, cash = 3, drillPrice = 10 })).toBe("save_drill")
	end)

	it("is only told to leave build mode to mine once they've stopped building", function()
		local step = Steps.next(state({ isBuilding = true })) :: Steps.Step
		expect(step.id).toBe("leave_build")
		expect(step.anchor).toBe("done")
		expect(step.patient).toBe(true)
	end)

	it("is helped again after removing everything", function()
		expect(idOf({ quest = 5, drills = 0, cash = 900, drillPrice = 10 })).toBe("place_drill")
	end)

	it("is pointed home from anywhere else", function()
		expect(idOf({ isHome = false })).toBe("go_home")
		expect(idOf(running({ isHome = false, quest = 6 }))).toBe("go_home")
	end)

	it("isn't sent home during an event on the Top Rim", function()
		local step = Steps.next(state({ isHome = false, rimEvent = true })) :: Steps.Step
		expect(step.id).toBe("join_event")
		expect(step.anchor).toBe("eventGo")
		expect(idOf({ isHome = true, rimEvent = true })).toBe("mine_ore")
		-- Once there, it leaves them to it.
		expect(Steps.next(state({ isHome = false, rimEvent = true, onRim = true }))).toBe(nil)
	end)

	it("is told to leave build mode first for the Shop, which it hides", function()
		local going = running({ quest = 4, bars = "whole", offer = "pickaxe_power", drills = 3, isBuilding = true })
		local step = Steps.next(state(going)) :: Steps.Step
		expect(step.id).toBe("shop_from_build")
		expect(step.anchor).toBe("done")
		-- Not in the middle of building something.
		expect(step.patient).toBe(true)
	end)

	it("isn't asked for another drill when there's nowhere for it", function()
		local going = running({ quest = 3, bars = "whole", cash = 900, questSeconds = 120 })
		expect(idOf(going)).toBe("second_drill")
		going.drillPrice = nil
		expect(idOf(going)).toBe(nil)
	end)
end)

it("hints at more drills and forges to a player who has stopped", function()
	local rich = { quest = 4, cash = 500, bars = "whole", forgePrice = 80, questSeconds = 120 }
	local function after(changes: { [string]: any }): Steps.Step
		local made = running(rich)
		for key, value in changes do
			made[key] = value
		end
		return Steps.next(state(made)) :: Steps.Step
	end
	expect(after({}).id).toBe("second_drill")
	expect(after({ loose = 1 }).id).toBe("join_drill")
	expect(after({ raw = 1 }).id).toBe("second_forge")
	expect(after({ raw = 1, cash = 70 }).id).toBe("second_drill")
	for _, changes in { {}, { loose = 1 }, { raw = 1 } } do
		expect(after(changes).patient).toBe(true)
	end
end)

it("points out whatever a quest has just let go up a Mk", function()
	local going = running({ quest = 7, bars = "whole", forgePrice = 80, upgrade = "forge" })
	local step = Steps.next(state(going)) :: Steps.Step
	expect(step.id).toBe("upgrade_part")
	expect(step.part).toBe("forge")
	expect(step.target).toBe("upgrade")
	expect(step.patient).toBe(true)
	going.upgrade = nil
	expect(idOf(going)).toBe(nil)
end)

it("says nothing to a player who has been deeper", function()
	expect(idOf({ layer = 2 })).toBe(nil)
	expect(idOf({ layer = 2, isHome = false })).toBe(nil)
	expect(idOf({ layer = 4, quest = 3, drills = 0 })).toBe(nil)
end)

it("always has something to say before the first line runs, whatever else is true", function()
	for quest = 1, 7 do
		for _, cash in { 0, 10, 1_000 } do
			for _, isBuilding in { false, true } do
				for _, bag in { 0, 5, 10 } do
					for _, ore in { "none", "broken" } do
						local step = Steps.next(state({
							quest = quest,
							cash = cash,
							isBuilding = isBuilding,
							bag = bag,
							drills = if ore == "none" then 0 else 1,
							ore = ore,
							drillPrice = 10,
						}))
						expect(step ~= nil).toBe(true)
					end
				end
			end
		end
	end
end)

describe("a Drill in hand with no free rock in view", function()
	it("points the way to a rock before anything else, such as the Shop, on a floor with no Drill yet", function()
		expect(Steps.rockFirst(true, false, nil, 0)).toBe(true)
		expect(Steps.rockFirst(true, false, "beltPath", 0)).toBe(true)
	end)

	it("leaves the guide be once a rock is in view, without a Drill, or while it points at a rock already", function()
		expect(Steps.rockFirst(true, true, nil, 0)).toBe(false)
		expect(Steps.rockFirst(false, false, nil, 0)).toBe(false)
		expect(Steps.rockFirst(true, false, "drillSpot", 0)).toBe(false)
		expect(Steps.rockFirst(true, false, "geodeSpot", 0)).toBe(false)
	end)

	it("doesn't lead from rock to rock once a Drill is down", function()
		expect(Steps.rockFirst(true, false, nil, 1)).toBe(false)
		expect(Steps.rockFirst(true, false, nil, 3)).toBe(false)
	end)
end)

describe("a met quest", function()
	it("points at the Claim button on the first quests", function()
		local step = Steps.next(state({ left = 0, claimable = true })) :: Steps.Step
		expect(step.id).toBe("claim_quest")
		expect(step.anchor).toBe("orderClaim")
		expect(idOf(running({ left = 0, claimable = true }))).toBe("claim_quest")
	end)

	it("leaves it to the card later on, and while building", function()
		expect(idOf(running({ quest = 3, left = 0, claimable = true }))).never.toBe("claim_quest")
		expect(idOf({ left = 0, claimable = true, isBuilding = true })).never.toBe("claim_quest")
	end)
end)

describe("once the first line works", function()
	-- A player whose Drill and Forge sell Sun Bars, with Cash to spare.
	local function working(changes: { [string]: any }): { [string]: any }
		local made = running({ quest = 5, bars = "whole", forgePrice = 80, cash = 5_000, drillPrice = 30 })
		for key, value in changes do
			made[key] = value
		end
		return made
	end

	it("never asks for more Drills while the quest is going well", function()
		expect(idOf(working({ questSeconds = 30 }))).toBe(nil)
		expect(idOf(working({}))).toBe(nil)
	end)

	it("suggests another Drill only when the quest is slow and they can easily pay for it", function()
		local step = Steps.next(state(working({ questSeconds = 200 }))) :: Steps.Step
		expect(step.id).toBe("second_drill")
		expect(step.patient).toBe(true)
		expect(step.once).toBe(true)
		expect(step.target).toBe("drillSpot")
		-- Not with only about enough for one.
		expect(idOf(working({ questSeconds = 200, cash = 60 }))).toBe(nil)
		-- Not with as many as they could want.
		expect(idOf(working({ questSeconds = 200, drills = 8 }))).toBe(nil)
	end)

	it("asks to join up a Drill that goes nowhere before anything new", function()
		local step = Steps.next(state(working({ questSeconds = 200, loose = 2 }))) :: Steps.Step
		expect(step.id).toBe("join_drill")
		expect(step.target).toBe("beltPath")
		expect(step.patient).toBe(true)
		-- With no way to show for the belt, it says nothing rather than ask for more.
		expect(idOf(working({ questSeconds = 200, loose = 2, beltPath = false }))).toBe(nil)
	end)

	it("only suggests a second Forge where there is a place to show", function()
		expect(idOf(working({ raw = 1 }))).toBe("second_forge")
		expect(idOf(working({ raw = 1, forgeSpot = false }))).toBe(nil)
	end)
end)

it("knows which part a step is about putting down", function()
	local step = Steps.next(state({ quest = 2, cash = 10, drillPrice = 10 })) :: Steps.Step
	expect(Steps.partOf(step)).toBe("drill")
	step = Steps.next(state({ quest = 2, cash = 10, drillPrice = 10, isBuilding = true, part = "drill" })) :: Steps.Step
	expect(Steps.partOf(step)).toBe("drill")
	expect(Steps.partOf(Steps.next(state({})) :: Steps.Step)).toBe(nil)
end)
