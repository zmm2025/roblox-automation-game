--!strict

local Codex = require("../../../src/shared/rules/Codex")
local Content = require("../../../src/shared/content/Content")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("Codex", function()
	it("finds each thing once", function()
		local codex = Codex.new()
		expect(#Codex.find(codex, { sunstone_ore = { none = 3, shiny = 1 } })).toBe(2)
		expect(Codex.find(codex, { sunstone_ore = { none = 1 }, sunstone_bar = { none = 1, golden = 0 } })).toEqual({
			{ item = "sunstone_bar", variant = "none" },
		})
		expect({ Codex.count(codex) }).toEqual({ 3, 0 })
	end)

	it("pays once for what has been found", function()
		local codex = Codex.new()
		Codex.find(codex, { sunstone_ore = { none = 1, golden = 1 } })
		expect(Codex.claim(codex, { item = "sunstone_ore", variant = "none" })).toBe(5)
		expect(Codex.claim(codex, { item = "sunstone_ore", variant = "golden" })).toBe(15)
		expect(Codex.claim(codex, { item = "sunstone_ore", variant = "golden" })).toBe(nil)
		expect(Codex.claim(codex, { item = "sunstone_ore", variant = "shiny" })).toBe(nil)
		expect(Codex.claim(codex, { item = "sunstone_bar", variant = "none" })).toBe(nil)
		expect(Codex.claim(codex, { item = "nonsense", variant = "nonsense" })).toBe(nil)
		expect({ Codex.count(codex) }).toEqual({ 2, 2 })
		expect(#Codex.find(codex, { sunstone_ore = { none = 1 } })).toBe(0)
	end)

	it("lists what there is to claim in the order of the content", function()
		local codex = Codex.new()
		Codex.find(codex, { sunstone_bar = { golden = 1, none = 1 }, sunstone_ore = { none = 1 } })
		Codex.claim(codex, { item = "sunstone_bar", variant = "none" })
		expect(Codex.unclaimed(codex)).toEqual({
			{ item = "sunstone_ore", variant = "none" },
			{ item = "sunstone_bar", variant = "golden" },
		})
	end)

	it("claims everything at once, and only once", function()
		local codex = Codex.new()
		Codex.find(codex, { sunstone_ore = { none = 1, shiny = 1 }, glowglass = { prismatic = 1 } })
		local sparks, claimed = Codex.claimAll(codex)
		expect(sparks).toBe(5 + 5 + 50)
		expect(#claimed).toBe(3)
		expect({ Codex.count(codex) }).toEqual({ 3, 3 })
		local again, none = Codex.claimAll(codex)
		expect(again).toBe(0)
		expect(#none).toBe(0)
	end)

	it("packs into bits by variant and back", function()
		local codex = Codex.new()
		Codex.find(codex, { sunstone_ore = { none = 1, golden = 1 }, pocket_star = { voidheart = 1 } })
		Codex.claim(codex, { item = "sunstone_ore", variant = "golden" })
		local packed = Codex.pack(codex)
		expect(packed).toEqual({
			{ item = "sunstone_ore", found = 0b00101, claimed = 0b00100 },
			{ item = "pocket_star", found = 0b10000, claimed = 0 },
		})
		expect(Codex.unpack(packed)).toEqual(codex)
		-- Fits the network's u8 and its list.
		expect(#Content.variants <= 8).toBe(true)
		expect(#Content.items <= 64).toBe(true)
	end)

	it("leaves out what it doesn't know when unpacking", function()
		expect(Codex.unpack({ { item = "nonsense", found = 1, claimed = 0 } })).toEqual({})
		expect(Codex.unpack({ { item = "sunstone_ore", found = 0, claimed = 0 } })).toEqual({})
	end)

	it("counts every find towards luck, claimed or not", function()
		local codex = Codex.new()
		expect(Codex.luckEntries(codex)).toBe(0)
		codex.sunstone_ore = { none = true, shiny = false }
		codex.sunstone_bar = { none = false }
		expect(Codex.luckEntries(codex)).toBe(3)
		expect(Codex.luckEntries(codex)).toBe((Codex.count(codex)))
	end)

	it("counts to the next step of luck", function()
		expect(Codex.luck(0)).toEqual({ percent = 0, into = 0, step = 10, left = 10 })
		expect(Codex.luck(7)).toEqual({ percent = 0, into = 7, step = 10, left = 3 })
		expect(Codex.luck(10)).toEqual({ percent = 1, into = 0, step = 10, left = 10 })
		expect(Codex.luck(29)).toEqual({ percent = 2, into = 9, step = 10, left = 1 })
	end)

	describe("pages", function()
		it("has a page for each layer, from the top, with every item once in the order of the content", function()
			local pages = Codex.pages(Codex.new(), 1)
			local seen = {}
			local lastLayer = 0
			for _, page in pages do
				expect(page.layer > lastLayer).toBe(true)
				lastLayer = page.layer
				for _, card in page.cards do
					expect(card.layer).toBe(page.layer)
					table.insert(seen, card.item)
				end
			end
			local expected = {}
			for _, item in Content.items do
				table.insert(expected, item.id)
			end
			table.sort(expected, function(a, b)
				local function place(id: string): (number, number)
					for index, item in Content.items do
						if item.id == id then
							return item.layer, index
						end
					end
					return 0, 0
				end
				local layerA, indexA = place(a)
				local layerB, indexB = place(b)
				return if layerA ~= layerB then layerA < layerB else indexA < indexB
			end)
			expect(seen).toEqual(expected)
			expect(#pages).toBe(6)
		end)

		it("opens the layers reached, and any with something found", function()
			local codex = Codex.new()
			Codex.find(codex, { prism_ore = { none = 1 } })
			local open = {}
			for _, page in Codex.pages(codex, 2) do
				open[page.layer] = page.open
			end
			expect(open).toEqual({ true, true, true, false, false, false })
		end)

		it("shows what of each item is found and to claim", function()
			local codex = Codex.new()
			Codex.find(codex, { sunstone_ore = { none = 1, shiny = 1, prismatic = 1 } })
			Codex.claim(codex, { item = "sunstone_ore", variant = "none" })
			local card = Codex.pages(codex, 1)[1].cards[1]
			expect(card.item).toBe("sunstone_ore")
			expect(card.known).toBe(true)
			expect(card.found).toBe(3)
			expect(card.unclaimed).toBe(2)
			expect(card.marks[1]).toEqual({ variant = "none", found = true, claimed = true })
			expect(card.marks[2]).toEqual({ variant = "shiny", found = true, claimed = false })
			expect(card.marks[3]).toEqual({ variant = "golden", found = false, claimed = false })
			expect(Codex.pages(codex, 1)[1].cards[2].known).toBe(false)
		end)

		it("ticks a layer when every item is found, and finishes it when every variant is", function()
			local codex = Codex.new()
			local all = {}
			for _, variant in Content.variants do
				all[variant.id] = 1
			end
			Codex.find(codex, { sunstone_ore = { none = 1 }, sunstone_bar = { none = 1 } })
			local page = Codex.pages(codex, 1)[1]
			expect(page.discovered).toBe(true)
			expect(page.complete).toBe(false)
			expect(page.found).toBe(2)
			expect(page.total).toBe(2 * #Content.variants)
			Codex.find(codex, { sunstone_ore = all, sunstone_bar = all })
			page = Codex.pages(codex, 1)[1]
			expect(page.complete).toBe(true)
			expect(page.found).toBe(page.total)
			expect(Codex.pages(codex, 1)[2].discovered).toBe(false)
		end)
	end)

	describe("maker", function()
		it("says how every item is made", function()
			for _, item in Content.items do
				local maker = Codex.maker(item.id)
				if #maker.by == 0 then
					error(`Nothing makes {item.id}`)
				end
			end
		end)

		it("digs ores, by drill and by hand", function()
			expect(Codex.maker("sunstone_ore")).toEqual({ by = { "drill", "pickaxe" }, inputs = {} })
			expect(Codex.maker("bolt_crystal")).toEqual({ by = { "drill", "pickaxe" }, inputs = {} })
			expect(Codex.maker("geode")).toEqual({ by = { "drill" }, inputs = {} })
		end)

		it("names a machine and what goes in", function()
			expect(Codex.maker("sunstone_bar")).toEqual({
				by = { "forge" },
				inputs = { { item = "sunstone_ore", count = 1 } },
			})
			expect(Codex.maker("gem_rare").by).toEqual({ "cracker", "pickaxe" })
			-- The plain recipe, not the boosted one.
			expect(Codex.maker("volt_coil").by).toEqual({ "forge" })
		end)
	end)
end)

describe("Codex.families", function()
	local function layer(number: number): { string }
		local items = {}
		for _, item in Content.items do
			if item.layer == number then
				table.insert(items, item.id)
			end
		end
		return items
	end

	it("puts an ore with what is made from it, and the Geode with its gems", function()
		local families = Codex.families(layer(2))
		expect(#families).toBe(2)
		expect(families[1]).toEqual({ "sporeglass_ore", "glowglass" })
		expect(families[2][1]).toBe("geode")
		expect(families[2]).toEqual({ "geode", "gem_common", "gem_uncommon", "gem_rare" })
	end)

	it("puts what is made from several ores, or from other layers, together last", function()
		expect(Codex.families(layer(3))).toEqual({
			{ "prism_ore", "prism_lens", "sun_prism" },
			{ "glow_lantern" },
			{ "gem_epic", "gem_legendary", "gem_mythic", "gem_secret" },
		})
		expect(Codex.familyOf("magma_cell")).toBe("ember_ore")
		expect(Codex.familyOf("heat_engine")).toBe("made")
	end)

	it("puts what a vein gives besides its ore with that ore", function()
		expect(Codex.familyOf("bolt_crystal")).toBe("voltite_ore")
		expect(Codex.familyOf("volt_coil")).toBe("voltite_ore")
	end)

	it("never moves an item: the families, one after another, are the layer's items in order", function()
		for number = 1, #Content.floors do
			local items = layer(number)
			local joined = {}
			for _, family in Codex.families(items) do
				for _, item in family do
					table.insert(joined, item)
				end
			end
			expect(joined).toEqual(items)
		end
	end)
end)
