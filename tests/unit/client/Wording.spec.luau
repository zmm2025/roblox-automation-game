--!strict
-- Every name the HUD looks up is there, for everything in the content.

local Content = require("../../../src/shared/content/Content")
local Strings = require("../../../src/shared/content/Strings")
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
	it("puts commas in what a Rush Quest asks for and what a Recore pays", function()
		expect(Wording.rush(1350, "Ember Ingot", 179)).toBe("Sell 1,350x Ember Ingot in 2:59")
		expect(Wording.rush(40, "Ember Ingot", 60)).toBe("Sell 40x Ember Ingot in 1:00")
		expect(Wording.shards(1250)).toBe("+1,250 Core Shards")
		expect(Wording.shards(14)).toBe("+14 Core Shards")
	end)

	it("counts the Giant Geode's crew, and says nothing before anyone has hit it", function()
		expect(Wording.crew(0)).toBe("")
		expect(Wording.crew(1)).toBe("1 miner smashing!")
		expect(Wording.crew(4)).toBe("4 miners smashing!")
	end)

	it("groups the digits of Sparks earned", function()
		expect(Wording.sparks(1200)).toBe("+1,200 Sparks")
	end)

	it("calls the Collection reward what it unlocks, luck, not the Collection itself", function()
		local name = Wording.reward(Wording.rewardKey({ kind = "codexLuck" }))
		expect(name).toBe("Luck from your Collection")
	end)

	it("says less and less of what a quest unlocks, for a card with little room", function()
		local function same(keys: { string }, wanted: { string })
			expect(table.concat(Wording.unlockLines(keys), " | ")).toBe(table.concat(wanted, " | "))
		end
		same({}, { "" })
		same({ "drill" }, { "Unlocks Drill", "Drill" })
		same({ "pickaxe_power", "bigger_bag" }, {
			"Unlocks Pickaxe Power and Bigger Bag",
			"Pickaxe Power and Bigger Bag",
			"Unlocks Pickaxe Power & more",
			"Pickaxe Power & more",
		})
		same({ "codex", "belt_speed", "core_boost" }, {
			"Unlocks Luck from your Collection & more",
			"Luck from your Collection & more",
		})
	end)

	it("names a boosted recipe and pictures it by what it makes", function()
		local name, icon = Wording.reward(Wording.rewardKey({ kind = "recipe", id = "boost_sun_prism" }))
		expect(name).toBe("Double Solar Crowns")
		expect(icon).toBe("sun_prism")
		local _, voltIcon = Wording.reward("boost_volt_coil")
		expect(voltIcon).toBe("volt_coil")
	end)

	it("says what a boosted recipe makes without its count, for the tip that shows the count", function()
		expect(Wording.made("boost_sun_prism")).toBe("Solar Crowns")
		for _, recipe in Content.recipes do
			if recipe.boosted then
				local made = Wording.made(recipe.id)
				named(made)
				-- The count is beside it already. A new recipe named "Double ..." fails here until it has an entry of its
				-- own in Strings.orders.made.
				expect(string.find(made, "Double") or string.find(made, "Triple")).toBe(nil)
			end
		end
	end)

	it("says Level, not Mk", function()
		expect(Wording.tier("drill", 2)).toBe("Drill Level 2")
		expect(Wording.reward("forge_mk3")).toBe("Forge Level 3")
		expect(Strings.tiers.short[2]).toBe("Lv 2")
	end)

	it("names together what goes into one machine", function()
		expect(Wording.together({})).toBe("")
		expect(Wording.together({ "Sun Bar" })).toBe("Sun Bar")
		expect(Wording.together({ "Prism Crystal", "Glowglass" })).toBe("Prism Crystal + Glowglass")
		expect(Wording.together({ "A", "B", "C" })).toBe("A + B + C")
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
				local goal = quest.goal :: any
				local order = {
					titleKey = goal.kind,
					itemId = goal.item or goal.tag or goal.id,
					progress = 0,
					goal = goal.count,
					by = goal.by,
					tier = goal.tier,
				}
				named(Wording.orderTitle(order))
				named(Wording.orderDone(order))
			end
		end
	end)

	it("words the new kinds of goal plainly", function()
		local function order(kind: string, id: string, count: number, more: { [string]: any }?): any
			local made: any = { titleKey = kind, itemId = id, progress = 0, goal = count }
			for key, value in (more or {}) :: { [string]: any } do
				made[key] = value
			end
			return made
		end
		expect(Wording.orderTitle(order("sell", "sunstone_ore", 20, { by = "belt" }))).toBe(
			"Sell 20x Sunstone from a Drill"
		)
		expect(Wording.orderTitle(order("have", "drill", 4))).toBe("Run 4 Drills")
		expect(Wording.orderTitle(order("have", "generator", 1))).toBe("Run 1 Generator")
		expect(Wording.orderTitle(order("have", "forge", 2, { tier = 2 }))).toBe("Upgrade 2 Forges to Level 2")
		expect(Wording.orderTitle(order("sell", "sunstone_bar", 2000))).toBe("Sell 2,000x Sun Bar")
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

	it("names what a Generator burns, with each fuel's icon, from the layers reached", function()
		local early, earlyIcons = Wording.fuels(1)
		expect(earlyIcons).toEqual({ "magma_cell" })
		expect(string.find(early, Wording.item("magma_cell"), 1, true) ~= nil).toBe(true)
		local late, lateIcons = Wording.fuels(6)
		expect(lateIcons).toEqual({ "magma_cell", "bolt_crystal" })
		expect(string.find(late, Wording.item("bolt_crystal"), 1, true) ~= nil).toBe(true)
		for _, icon in lateIcons do
			pictured(icon)
		end
		expect(early).toBe("Generators need Magma Cells")
		expect(late).toBe("Generators need Magma Cells or Bolt Crystals")
	end)

	it("says what the next level of each upgrade changes, beside what there is now", function()
		expect(Wording.upgradeNext("pickaxe_power", 2, 0)).toBe("Next: 4 ore per hit (now 2)")
		expect(Wording.upgradeNext("bigger_bag", 4, 0)).toBe("Next: holds 160 items (now 80)")
		expect(Wording.upgradeNext("belt_speed", 1, 0)).toBe("Next: Belts move 2x as fast")
		-- Core Boost says what one more level is worth a second: a tenth of what sells at its normal price.
		expect(Wording.upgradeNext("core_boost", 1, 100)).toBe("Next: +10% on all sales, about +$10/s")
		expect(Wording.upgradeNext("core_boost", 11, 200)).toBe("Next: +10% on all sales, about +$10/s")
		expect(Wording.upgradeNext("core_boost", 3, 0)).toBe("Next: +10% on all sales (now +20%)")
		expect(Wording.upgradeNext("offline_vault", 1, 0)).toBe(nil)
		expect(Wording.upgradeNext("pickaxe_power", #Content.upgrades.pickaxe_power, 0)).toBe(nil)
	end)

	it("puts commas in a Core Boost of 1,000% or more", function()
		expect(Wording.upgradeLevel("core_boost", 100)).toBe("Everything sells for 990% more")
		expect(Wording.upgradeLevel("core_boost", 251)).toBe("Everything sells for 2,500% more")
		expect(Wording.upgradeNext("core_boost", 201, 0)).toBe("Next: +10% on all sales (now +2,000%)")
	end)

	it("puts what Gold Rush and Overdrive do on their chips", function()
		expect(Strings.events.goldRush.chip ~= nil).toBe(true)
		expect(string.find(Strings.events.goldRush.chip, "3x", 1, true) ~= nil).toBe(true)
		expect(string.find(Strings.events.overdrive.chip, "2x", 1, true) ~= nil).toBe(true)
	end)
end)

describe("Wording.unlocks", function()
	it("names one unlock, both of two, and the first two of three or more", function()
		local drill, belt = Wording.reward("drill"), Wording.reward("belt")
		expect(Wording.unlocks({})).toBe("")
		expect(Wording.unlocks({ "drill" })).toBe(`Unlocks {drill}`)
		expect(Wording.unlocks({ "drill", "belt" })).toBe(`Unlocks {drill} and {belt}`)
		expect(Wording.unlocks({ "drill", "belt", "forge", "splitter" })).toBe(`Unlocks {drill}, {belt} & more`)
	end)

	it("says there are more on the card too, without a number that reads as a bonus", function()
		expect(Wording.unlockCard({ "Drill" })).toBe("Drill")
		expect(Wording.unlockCard({ "Drill", "Belt" })).toBe("Drill + Belt")
		expect(Wording.unlockCard({ "Collection Luck", "Belt Speed", "Core Boost" })).toBe(
			"Collection Luck + Belt Speed & more"
		)
	end)
end)

describe("Wording.meteor", function()
	-- About what workspace:GetServerTimeNow() gives.
	local NOW = 1_766_500_000

	it("says the hits left, and counts down only the last 15 seconds", function()
		expect(Wording.meteor(8, NOW + 80, NOW)).toBe("8 hits")
		expect(Wording.meteor(8, NOW + 15.01, NOW)).toBe("8 hits")
		expect(Wording.meteor(8, NOW + 15, NOW)).toBe("8 hits  0:15")
		expect(Wording.meteor(3, NOW + 4.2, NOW)).toBe("3 hits  0:05")
		expect(Wording.meteor(3, NOW + 0.1, NOW)).toBe("3 hits  0:01")
	end)

	it("stops at nothing while the word that it has gone is on its way", function()
		expect(Wording.meteor(2, NOW, NOW)).toBe("2 hits  0:00")
		expect(Wording.meteor(2, NOW - 1, NOW)).toBe("2 hits  0:00")
	end)

	it("has no countdown for one that doesn't go", function()
		expect(Wording.meteor(5, 0, NOW)).toBe("5 hits")
	end)
end)
