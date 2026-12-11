--!strict

local Content = require("../../../src/shared/content/Content")
local Settings = require("../../../src/shared/rules/Settings")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("Settings", function()
	it("lets tubes have one of the channels", function()
		for _, typeId in { "tube_in", "tube_out" } do
			for channel = 0, Settings.CHANNELS do
				expect(Settings.isValid(typeId, channel)).toBe(true)
			end
			expect(Settings.isValid(typeId, Settings.CHANNELS + 1)).toBe(false)
			expect(Settings.isValid(typeId, -1)).toBe(false)
			expect(Settings.isValid(typeId, 1.5)).toBe(false)
		end
		expect(Settings.channel(0)).toBe(1)
		expect(Settings.channel(Settings.CHANNELS)).toBe(Settings.CHANNELS)
		expect(Settings.channel(99)).toBe(1)
	end)

	it("lets a Sorter filter any item, any rare variant, or nothing", function()
		expect(Settings.isValid("sorter", Settings.NO_FILTER)).toBe(true)
		expect(Settings.isValid("sorter", Settings.ANY_VARIANT)).toBe(true)
		for index in Content.items do
			expect(Settings.isValid("sorter", index)).toBe(true)
		end
		expect(Settings.isValid("sorter", #Content.items + 1)).toBe(false)
	end)

	it("lets a lift go either way, and nothing else have a setting", function()
		expect(Settings.isValid("lift", 0)).toBe(true)
		expect(Settings.isValid("lift", 1)).toBe(true)
		expect(Settings.isValid("lift", 2)).toBe(false)
		for _, typeId in { "belt", "drill", "forge", "generator", "splitter" } do
			expect(Settings.isValid(typeId, 0)).toBe(true)
			expect(Settings.isValid(typeId, 1)).toBe(false)
		end
		expect(Settings.isValid("nonsense", 0)).toBe(false)
	end)

	it("can be changed once placed only on Sorters and tubes", function()
		expect(Settings.isConfigurable("sorter")).toBe(true)
		expect(Settings.isConfigurable("tube_in")).toBe(true)
		expect(Settings.isConfigurable("tube_out")).toBe(true)
		expect(Settings.isConfigurable("lift")).toBe(false)
		expect(Settings.isConfigurable("belt")).toBe(false)
	end)

	it("turns filters into configs and back", function()
		for index, item in Content.items do
			expect(Settings.filterConfig(item.id)).toBe(index)
			expect(Settings.filterId(index)).toBe(item.id)
		end
		expect(Settings.filterId(Settings.filterConfig("any_variant") :: number)).toBe("any_variant")
		expect(Settings.filterId(Settings.NO_FILTER)).toBe(nil)
		expect(Settings.filterConfig("nonsense")).toBe(nil)
	end)

	it("offers the items a player has reached, the newest first and gems last", function()
		local first = Settings.filterChoices(1)
		for _, id in first do
			local item = Content.items[Settings.filterConfig(id) :: number]
			expect(item.layer).toBe(1)
		end
		local deepest = Settings.filterChoices(#Content.floors)
		expect(#deepest).toBe(#Content.items)
		local firstItem = Content.items[Settings.filterConfig(deepest[1]) :: number]
		expect(firstItem.layer).toBe(#Content.floors)
		local last = Content.items[Settings.filterConfig(deepest[#deepest]) :: number]
		expect(last.kind).toBe("gem")
	end)
end)
