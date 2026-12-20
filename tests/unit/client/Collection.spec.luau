--!strict
-- The Collection: the one screen for every item and how to get it. Recipes and the More menu are part of it now, and
-- the names players see are the plain ones from the first playtest.

local fs = require("@lune/fs")

local Content = require("../../../src/shared/content/Content")
local Strings = require("../../../src/shared/content/Strings")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function read(path: string): string
	return fs.readFile(path)
end

-- Every player-visible string, with where it is.
local function eachString(value: any, path: string, visit: (string, string) -> ())
	if type(value) == "string" then
		visit(path, value)
	elseif type(value) == "table" then
		for key, inner in value do
			eachString(inner, `{path}.{key}`, visit)
		end
	end
end

describe("the Collection", function()
	it("is the only screen for recipes: no Recipes or More screen, and no way to one", function()
		expect(fs.isFile("src/client/ui/screens/RecipesScreen.luau")).toBe(false)
		local store = read("src/client/state/Store.luau")
		local screenType = string.match(store, "export type Screen = ([^\n]+)") :: string
		expect((string.find(screenType, '"recipes"', 1, true))).toBe(nil)
		expect((string.find(screenType, '"more"', 1, true))).toBe(nil)
		expect((string.find(store, "openRecipes", 1, true))).toBe(nil)
		for _, path in { "src/client/ui/screens/Screens.luau", "src/client/ui/hud/Rail.luau" } do
			local source = read(path)
			expect((string.find(source, 'screen = "more"', 1, true))).toBe(nil)
			expect((string.find(source, "recipes =", 1, true))).toBe(nil)
			expect((string.find(source, "RecipesScreen", 1, true))).toBe(nil)
		end
	end)

	it("opens from the quest cards, at how to make what they ask for", function()
		local hud = read("src/client/ui/hud/Hud.luau")
		expect(string.find(hud, "RecipeBook.questTarget(Store.order())", 1, true) ~= nil).toBe(true)
		expect(string.find(hud, "RecipeBook.itemFor(rush.item)", 1, true) ~= nil).toBe(true)
		expect(Strings.hud.orderCard.hint).toBe("Tap to view recipe")
	end)

	it("is called the Collection", function()
		expect(Strings.codex.title).toBe("Collection")
		expect(Strings.hud.codex).toBe("Collection")
	end)

	it("uses the plain names", function()
		local names = {}
		for _, item in Content.items do
			names[item.id] = Strings.items[item.id].name
		end
		expect(names.gem_common).toBe("Quartz")
		expect(names.gem_uncommon).toBe("Jade")
		expect(names.gem_rare).toBe("Sapphire")
		expect(names.gem_epic).toBe("Amethyst")
		expect(names.gem_legendary).toBe("Diamond")
		expect(names.gem_mythic).toBe("Ruby")
		expect(names.gem_secret).toBe("Opal")
		expect(names.prism_lens).toBe("Prism Crystal")
		expect(Strings.variants.shiny.name).toBe("Shiny")
		expect(Strings.variants.voidheart.name).toBe("Cosmic")
		expect(Strings.variants.golden.name).toBe("Golden")
		expect(Strings.variants.prismatic.name).toBe("Prismatic")
		expect(Strings.tiers[2]).toBe("Level 2")
		expect(Strings.settings.hideOtherItems).toBe("Hide other players' items")
	end)

	it("never shows the old names", function()
		local old = {
			"Codex",
			"Sparkling",
			"Top Rim",
			"Dig. Build. Sell.",
			"Voidheart",
			"VOIDHEART",
			"Mk ",
			"Cloud Quartz",
			"Glow Jade",
			"Sky Sapphire",
			"Royal Amethyst",
			"Solar Diamond",
			"Dragon Ruby",
			"Rainbow Heart",
			"Prism Lens",
			"Recipes",
			"Tap to track",
			"Hide Other Items",
		}
		local found = {}
		eachString(Strings, "Strings", function(path, text)
			for _, name in old do
				if string.find(text, name, 1, true) then
					table.insert(found, `{path}: {text}`)
				end
			end
		end)
		expect(found).toEqual({})
	end)
end)
