--!strict

local Codex = require("../../../src/shared/rules/Codex")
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
end)
