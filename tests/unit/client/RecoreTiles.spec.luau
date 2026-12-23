--!strict
-- The Recore screen's tiles say what a Recore does, each with a picture the game has and a word or two.

local Content = require("../../../src/shared/content/Content")
local Strings = require("../../../src/shared/content/Strings")
local Upgrades = require("../../../src/shared/rules/Upgrades")
local harness = require("../../harness")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

local Atlas = place.load("src/shared/Icons")
local Icons = place.load("src/client/ui/Icons")
local RecoreTiles = place.load("src/client/ui/RecoreTiles")
local Wording = place.load("src/client/ui/Wording")

local LABELS: { [string]: string } = Strings.recore.tiles

local function find(list: { any }, id: string): any
	for _, tile in list do
		if tile.id == id then
			return tile
		end
	end
	error(`there is no tile called {id}`)
end

describe("the Recore screen's tiles", function()
	it("each have a picture and a label of one or two words, and none is there twice", function()
		local seen: { [string]: boolean } = {}
		for _, list in { RecoreTiles.keeps, RecoreTiles.resets } do
			expect(#list).toBe(5)
			for _, tile in list do
				expect(Atlas.has(tile.icon) or Icons.exists(tile.icon)).toBe(true)
				local label = LABELS[tile.id]
				local _, spaces = string.gsub(label, " ", "")
				expect(#label > 0 and spaces <= 1).toBe(true)
				expect(seen[tile.id]).toBe(nil)
				seen[tile.id] = true
			end
		end
		for id in LABELS do
			expect(seen[id]).toBe(true)
		end
	end)

	it("puts each upgrade's picture on the side a Recore puts the upgrade", function()
		local sides: { [string]: { [string]: boolean } } = { keeps = {}, resets = {} }
		for id in Content.upgrades do
			local _, icon = Wording.upgrade(id)
			sides[if Upgrades.resets(id) then "resets" else "keeps"][icon] = true
		end
		expect(sides.keeps[find(RecoreTiles.keeps, "sparkUpgrades").icon]).toBe(true)
		expect(sides.resets[find(RecoreTiles.resets, "cashUpgrades").icon]).toBe(true)
	end)
end)
