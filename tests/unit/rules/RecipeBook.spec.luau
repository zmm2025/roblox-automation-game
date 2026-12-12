--!strict

local Content = require("../../../src/shared/content/Content")
local RecipeBook = require("../../../src/shared/rules/RecipeBook")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("RecipeBook", function()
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
		expect(way.inputs[2].item).toBe("sunstone_bar")
		expect(way.inputs[2].count).toBe(2)
		expect(way.count).toBe(1)
	end)

	it("gives a gem's chance from each Geode", function()
		local page = RecipeBook.page("gem_common")
		local way = page.ways[1]
		expect(way.kind).toBe("crack")
		expect(way.by[1]).toBe("cracker")
		expect(way.inputs[1].item).toBe("geode")
		expect(way.chance).toBe(600)
		expect(RecipeBook.page("gem_secret").ways[1].chance).toBe(1)
	end)

	it("leaves boosted recipes out until they are unlocked", function()
		expect(#RecipeBook.page("volt_coil").ways).toBe(1)
		local page = RecipeBook.page("volt_coil", { boost_volt_coil = true })
		expect(#page.ways).toBe(2)
		expect(page.ways[2].boosted).toBe(true)
		expect(page.ways[2].count).toBe(2)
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
end)
