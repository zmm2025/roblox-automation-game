--!strict

local Content = require("../../../src/shared/content/Content")
local RecipeBook = require("../../../src/shared/rules/RecipeBook")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("RecipeBook", function()
	it("identifies the source rock for every drop, including the Storm Vein cycle", function()
		for _, floor in Content.floors do
			for _, node in floor.nodes do
				local drops: { string } = node.cycle or { node.item }
				for _, item in drops do
					local way = RecipeBook.page(item).ways[1]
					expect(way.nodeItem).toBe(node.item)
					expect(#way.by).toBe(if item == "geode" then 1 else 2)
				end
			end
		end
	end)

	it("says an ore is dug by a Drill or the pickaxe, and what it goes into", function()
		local page = RecipeBook.page("sunstone_ore")
		expect(#page.ways).toBe(1)
		expect(page.ways[1].kind).toBe("dig")
		expect(table.concat(page.ways[1].by, ",")).toBe("drill,pickaxe")
		expect(table.find(page.uses, "sunstone_bar") ~= nil).toBe(true)
		expect(page.value).toBe(2)
	end)

	it("shows a machine's recipe: its inputs, the machine and how many come out", function()
		local page = RecipeBook.page("sun_prism")
		local way = page.ways[1]
		expect(way.kind).toBe("make")
		expect(way.by[1]).toBe("assembler")
		expect(#way.inputs).toBe(2)
		expect(way.inputs[1].item).toBe("prism_lens")
		expect(way.inputs[2].item).toBe("prism_ore")
		expect(way.inputs[2].count).toBe(1)
		expect(way.count).toBe(1)
	end)

	it("gives a gem's chance from each Geode", function()
		local page = RecipeBook.page("gem_common")
		local way = page.ways[1]
		expect(way.kind).toBe("crack")
		expect(way.by[1]).toBe("cracker")
		expect(way.inputs[1].item).toBe("geode")
		expect(way.chance).toBe(630_000)
		-- Until a quest unlocks the rarer gems, theirs is the chance they will have, fine enough to tell Ruby and Opal apart.
		expect(RecipeBook.page("gem_mythic").ways[1].chance).toBe(900)
		expect(RecipeBook.page("gem_secret").ways[1].chance).toBe(100)
		expect(#RecipeBook.page("gem_secret").ways).toBe(1)
		-- Once it has, only the one chance shows.
		local unlocked = { crack_geode_rare = true }
		expect(#RecipeBook.page("gem_common", unlocked).ways).toBe(1)
		expect(RecipeBook.page("gem_common", unlocked).ways[1].chance).toBe(600_000)
	end)

	it("lists a boosted recipe as locked, with the quest that unlocks it, until it is unlocked", function()
		local locked = RecipeBook.page("volt_coil")
		expect(#locked.ways).toBe(2)
		expect(locked.ways[1].locked).toBe(nil)
		expect(locked.ways[2].locked).toBe(true)
		expect(locked.ways[2].unlockLayer).toBe(5)
		expect(locked.ways[2].unlockQuest).toBe(2)
		local page = RecipeBook.page("volt_coil", { boost_volt_coil = true })
		expect(#page.ways).toBe(2)
		expect(page.ways[2].boosted).toBe(true)
		expect(page.ways[2].locked).toBe(nil)
		expect(page.ways[2].count).toBe(2)
	end)

	-- G291: Sun Bars had no use after layer 1. A Prism Crystal and a Sun Bar make two Solar Crowns, once layer 3's fifth
	-- quest has unlocked it.
	it("shows both ways to make a Solar Crown, and a Sun Bar going into one once that is unlocked", function()
		local locked = RecipeBook.page("sun_prism")
		expect(#locked.ways).toBe(2)
		expect(locked.ways[1].recipe).toBe("assemble_sun_prism")
		expect(locked.ways[2].recipe).toBe("boost_sun_prism")
		expect(locked.ways[2].locked).toBe(true)
		expect(locked.ways[2].count).toBe(2)
		expect(locked.ways[2].inputs[2].item).toBe("sunstone_bar")
		expect(locked.ways[2].unlockLayer).toBe(3)
		expect(locked.ways[2].unlockQuest).toBe(5)
		expect(table.find(RecipeBook.page("sunstone_bar").uses, "sun_prism")).toBe(nil)

		local unlocked = { boost_sun_prism = true }
		local page = RecipeBook.page("sun_prism", unlocked)
		expect(page.ways[2].locked).toBe(nil)
		expect(page.ways[2].boosted).toBe(true)
		expect(table.find(RecipeBook.page("sunstone_bar", unlocked).uses, "sun_prism") ~= nil).toBe(true)
		local layer = RecipeBook.unlockedBy("boost_sun_prism")
		expect(layer).toBe(3)
	end)

	-- Sun Bars go into Starsteel too, two for a Stardust, once layer 6's fifth quest, the visit back to layer 1, has
	-- unlocked it.
	it("shows both ways to make Starsteel, and a Sun Bar going into it once that is unlocked", function()
		local locked = RecipeBook.page("starsteel")
		expect(#locked.ways).toBe(2)
		expect(locked.ways[1].recipe).toBe("forge_starsteel")
		expect(locked.ways[2].recipe).toBe("boost_starsteel")
		expect(locked.ways[2].locked).toBe(true)
		expect(locked.ways[2].count).toBe(2)
		expect(locked.ways[2].inputs[2].item).toBe("sunstone_bar")
		expect(locked.ways[2].unlockLayer).toBe(6)
		expect(locked.ways[2].unlockQuest).toBe(5)
		expect(table.find(RecipeBook.page("sunstone_bar").uses, "starsteel")).toBe(nil)

		local unlocked = { boost_starsteel = true }
		expect(RecipeBook.page("starsteel", unlocked).ways[2].locked).toBe(nil)
		expect(table.find(RecipeBook.page("sunstone_bar", unlocked).uses, "starsteel") ~= nil).toBe(true)
		local lines = RecipeBook.newLines({}, { "boost_starsteel" }, false)
		expect(lines[1].inputs).toEqual({ "stardust", "sunstone_bar" })
		expect(lines[1].output).toBe("starsteel")
		expect(lines[1].count).toBe(2)
	end)

	it("has a way to get every item", function()
		for _, item in Content.items do
			expect(#RecipeBook.page(item.id).ways > 0).toBe(true)
		end
	end)

	it("opens on what the quest asks for, or the first gem for any Gem", function()
		expect(RecipeBook.opening(nil, { itemId = "glowglass", titleKey = "sell" })).toBe("glowglass")
		expect(RecipeBook.opening(nil, { itemId = "gem", titleKey = "sellTag" })).toBe("gem_common")
		expect(RecipeBook.opening("prism_lens", { itemId = "glowglass", titleKey = "sell" })).toBe("prism_lens")
		expect(RecipeBook.opening(nil, nil)).toBe(Content.items[1].id)
	end)

	-- The playtest's dead end: on Layer 3, with the Crafter just unlocked and "Sell 40x Solar Crown" up, the Solar Crown
	-- had never been made, so its page showed only "Make it in a Crafter!".
	it("shows the recipe of the Solar Crown that a quest asks for before one has been made", function()
		local knowledge = {
			found = { sunstone_ore = true, sunstone_bar = true, prism_ore = true, prism_lens = true },
			reached = 3,
			asked = RecipeBook.asked({ "sun_prism" }),
		}
		local seen = RecipeBook.seen("sun_prism", knowledge)
		expect(seen.recipe).toBe(true)
		expect(seen.named).toBe(true)
		expect(seen.found).toBe(false)
		-- And what goes in, by name and picture.
		for _, input in RecipeBook.page("sun_prism").ways[1].inputs do
			expect(RecipeBook.seen(input.item, knowledge).named).toBe(true)
		end
	end)

	it("always shows the recipe of whatever the Core Quest or a Rush Quest asks for, on any layer", function()
		for _, item in Content.items do
			local knowledge = { found = {}, reached = 1, asked = RecipeBook.asked({ nil, item.id }) }
			local seen = RecipeBook.seen(item.id, knowledge)
			expect(seen.recipe).toBe(true)
			expect(seen.named).toBe(true)
			expect(#RecipeBook.page(item.id).ways > 0).toBe(true)
		end
	end)

	it("shows every recipe on the layers reached, and keeps only a gem's name a secret until it is found", function()
		local knowledge = { found = {}, reached = 2, asked = {} }
		expect(RecipeBook.seen("glowglass", knowledge)).toEqual({ found = false, named = true, recipe = true })
		expect(RecipeBook.seen("gem_rare", knowledge)).toEqual({ found = false, named = false, recipe = true })
		expect(RecipeBook.seen("prism_lens", knowledge)).toEqual({ found = false, named = false, recipe = false })
		knowledge.found.gem_rare = true
		expect(RecipeBook.seen("gem_rare", knowledge)).toEqual({ found = true, named = true, recipe = true })
	end)

	it("names no single item for a quest that takes any Gem", function()
		expect(RecipeBook.asked({ "gem", "glowglass" })).toEqual({ glowglass = true })
	end)

	it("opens a quest card on how to make what it asks for, until the quest is done", function()
		expect(RecipeBook.questTarget({ itemId = "sun_prism", ready = false })).toBe("sun_prism")
		expect(RecipeBook.questTarget({ itemId = "glowglass" })).toBe("glowglass")
		expect(RecipeBook.questTarget({ itemId = "gem" })).toBe("gem_common")
		expect(RecipeBook.questTarget({ itemId = "glowglass", ready = true })).toBe(nil)
		expect(RecipeBook.questTarget(nil)).toBe(nil)
	end)

	it("gives a picture line for each boosted recipe a quest has just unlocked, and none on joining", function()
		local before = { crack_geode_rare = true }
		local now = { "crack_geode_rare", "boost_sun_prism" }
		expect(RecipeBook.newLines(before, now, true)).toEqual({})
		expect(RecipeBook.newLines(before, now, false)).toEqual({
			{ recipe = "boost_sun_prism", inputs = { "prism_lens", "sunstone_bar" }, output = "sun_prism", count = 2 },
		})
		-- The rarer gems only change chances, so they have no line.
		expect(RecipeBook.newLines({}, { "crack_geode_rare" }, false)).toEqual({})
		-- Two at once give two lines.
		expect(#RecipeBook.newLines({}, { "boost_volt_coil", "boost_magma_cell" }, false)).toBe(2)
	end)

	it("says which layer an ingredient from another layer comes from", function()
		expect(RecipeBook.fromLayer("sunstone_bar", "sun_prism")).toBe(1)
		expect(RecipeBook.fromLayer("prism_lens", "sun_prism")).toBe(nil)
		expect(RecipeBook.fromLayer("glow_lantern", "heat_engine")).toBe(3)
	end)
end)
