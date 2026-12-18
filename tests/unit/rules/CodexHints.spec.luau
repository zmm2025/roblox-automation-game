--!strict

local CodexHints = require("../../../src/shared/rules/CodexHints")
local Content = require("../../../src/shared/content/Content")
local Strings = require("../../../src/shared/content/Strings")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("CodexHints", function()
	it("sends players to crack Geodes for a gem", function()
		for _, item in { "gem_common", "gem_rare", "gem_secret" } do
			expect((CodexHints.of(item))).toBe("crackGeodes")
		end
		expect(CodexHints.text("gem_mythic")).toBe("Crack Geodes to find this!")
	end)

	it("sends them to the right layer for an ore", function()
		expect({ CodexHints.of("prism_ore") } :: { any }).toEqual({ "mineOre", { layer = 3 } } :: { any })
		expect(CodexHints.text("sunstone_ore")).toBe("Mine it on Layer 1!")
		-- Bolt Crystals come out of the storm veins with Voltite.
		expect({ CodexHints.of("bolt_crystal") } :: { any }).toEqual({ "mineOre", { layer = 5 } } :: { any })
	end)

	it("says a Geode comes from a Drill on a Geode rock", function()
		expect(CodexHints.text("geode")).toBe("Put a Drill on a Geode rock on Layer 2!")
	end)

	it("names the machine that makes a part", function()
		expect(CodexHints.text("sunstone_bar")).toBe("Make it in a Forge!")
		expect(CodexHints.text("sun_prism")).toBe("Make it in a Crafter!")
	end)

	it("has words for every item", function()
		for _, item in Content.items do
			local key = CodexHints.of(item.id)
			expect(key).never.toBe("unknown")
			expect(type((Strings.codex.hints :: any)[key])).toBe("string")
		end
		expect(CodexHints.text("nonsense")).toBe(Strings.codex.hints.unknown)
	end)
end)
