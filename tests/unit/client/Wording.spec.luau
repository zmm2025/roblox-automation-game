--!strict
-- Every name the HUD looks up is there, for everything in the content.

local Content = require("../../../src/shared/content/Content")
local harness = require("../../harness")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

local Atlas = place.load("src/shared/Icons")
local Icons = place.load("src/client/ui/Icons")
local Wording = place.load("src/client/ui/Wording")

-- An icon from the art, or one drawn from shapes.
local function pictured(icon: string)
	expect(Atlas.has(icon) or Icons.exists(icon)).toBe(true)
end

local function named(name: string)
	expect(type(name)).toBe("string")
	expect(#name > 0).toBe(true)
end

describe("Wording", function()
	it("calls the Codex reward what it unlocks, Codex Luck, not the Codex itself", function()
		local name = Wording.reward(Wording.rewardKey({ kind = "codexLuck" }))
		expect(name).toBe("Codex Luck")
	end)

	it("hints at how to find what isn't found yet", function()
		expect(Wording.findHint("gem_rare")).toBe("Crack Geodes, or mine the dark rocks, to find this!")
		expect(Wording.findHint("glowglass")).toBe("Make it in a Forge to find this!")
		for _, item in Content.items do
			named(Wording.findHint(item.id))
		end
	end)

	it("names and pictures everything that a quest unlocks", function()
		for _, quests in Content.quests do
			for _, quest in quests do
				for _, unlock in quest.unlocks do
					local name, icon = Wording.reward(Wording.rewardKey(unlock))
					named(name)
					pictured(icon)
				end
			end
		end
	end)

	it("words every goal of every quest", function()
		for _, quests in Content.quests do
			for _, quest in quests do
				local goals: { any } = { quest.goal }
				for _, goal in (quest.more or {}) :: { any } do
					table.insert(goals, goal)
				end
				for index, goal in goals do
					local order = {
						titleKey = goal.kind,
						itemId = goal.item or goal.tag,
						progress = 0,
						goal = goal.count,
						part = index,
						parts = #goals,
					}
					named(Wording.orderTitle(order))
				end
			end
		end
	end)

	it("names and pictures every item and building", function()
		for _, item in Content.items do
			named(Wording.item(item.id))
			pictured(item.id)
		end
		for _, building in Content.buildings do
			named(Wording.building(building.id))
			pictured(building.id)
			for tier in building.tiers do
				named(Wording.tier(building.id, tier))
			end
		end
	end)

	it("says what every level of every upgrade gives", function()
		for id, levels in Content.upgrades do
			local name, icon = Wording.upgrade(id)
			named(name)
			pictured(icon)
			for level in levels do
				named(Wording.upgradeLevel(id, level))
			end
		end
	end)
end)
