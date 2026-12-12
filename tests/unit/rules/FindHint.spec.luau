--!strict

local Content = require("../../../src/shared/content/Content")
local FindHint = require("../../../src/shared/rules/FindHint")
local Strings = require("../../../src/shared/content/Strings")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("FindHint", function()
	it("says an ore is mined from its rocks", function()
		expect((FindHint.of("sunstone_ore"))).toBe("ore")
		expect((FindHint.of("stardust"))).toBe("ore")
	end)

	it("says a Bolt Crystal comes from the mixed rocks, like an ore", function()
		expect((FindHint.of("bolt_crystal"))).toBe("ore")
	end)

	it("says a Geode is drilled from the dark rocks", function()
		expect((FindHint.of("geode"))).toBe("geode")
	end)

	it("says a gem is cracked out of a Geode, by a Geode Cracker", function()
		local key, machine = FindHint.of("gem_mythic")
		expect(key).toBe("gem")
		expect(machine).toBe("cracker")
	end)

	it("names the machine that makes a part or a product", function()
		local key, machine = FindHint.of("sunstone_bar")
		expect(key).toBe("made")
		expect(machine).toBe("forge")
		key, machine = FindHint.of("glow_lantern")
		expect(key).toBe("made")
		expect(machine).toBe("assembler")
	end)

	it("says anything nothing makes comes from events", function()
		expect((FindHint.of("not_an_item"))).toBe("event")
	end)

	it("has words for every item's hint", function()
		for _, item in Content.items do
			local key = FindHint.of(item.id)
			expect(type((Strings.codex.hints :: any)[key])).toBe("string")
		end
	end)
end)
