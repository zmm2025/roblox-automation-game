--!strict

local Sources = require("../../../src/shared/rules/Sources")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("where an item comes from", function()
	it("is the first layer with a rock for an ore", function()
		expect(Sources.layerOf("sunstone_ore")).toBe(1)
		expect(Sources.layerOf("sporeglass_ore")).toBe(2)
	end)

	it("is the layer of what goes in, for something made", function()
		expect(Sources.layerOf("sunstone_bar")).toBe(1)
		expect(Sources.layerOf("glowglass")).toBe(2)
		expect(Sources.layerOf("glow_lantern")).toBe(3)
	end)

	it("is nothing for gems", function()
		expect(Sources.layerOf("gem_common")).toBe(nil)
	end)

	it("says which part of it has to come down from a layer above", function()
		expect(Sources.fromAbove("glow_lantern")).toBe("glowglass")
		expect(Sources.fromAbove("sunstone_bar")).toBe(nil)
		expect(Sources.fromAbove("glowglass")).toBe(nil)
	end)
end)
