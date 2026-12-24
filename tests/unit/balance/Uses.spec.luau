--!strict

local Content = require("../../../src/shared/content/Content")
local Upgrades = require("../../../src/shared/content/Upgrades")
local Uses = require("../../../tools/balance/uses")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("the list of what there is to use", function()
	local uses = Uses.new()

	it("has every building, Level, recipe, item, upgrade and event in the content", function()
		local missing: { string } = {}
		local function need(key: string)
			if uses[key] == nil then
				table.insert(missing, key)
			end
		end
		for _, def in Content.buildings do
			need(Uses.building(def.id, 1))
			if def.id ~= "belt" and def.tiersWith == nil then
				need(Uses.building(def.id, #def.tiers))
			end
		end
		for _, recipe in Content.recipes do
			need(`recipe {recipe.id}`)
		end
		for _, item in Content.items do
			need(`item {item.id}`)
		end
		for id in Upgrades do
			need(`upgrade {id}`)
		end
		for _, kind in Content.events.server.kinds do
			need(`event {kind.id}`)
		end
		expect(missing).toEqual({})
	end)

	it("gives a reason only for something on the list", function()
		for key in Uses.WHY do
			expect(uses[key] ~= nil).toBe(true)
		end
	end)

	it("starts with nothing used, always in the same order", function()
		local list = Uses.list(uses)
		for at, use in list do
			expect(use.count).toBe(0)
			local before = list[at - 1]
			expect(before == nil or before.group < use.group or (before.group == use.group and before.key < use.key)).toBe(
				true
			)
		end
	end)
end)
