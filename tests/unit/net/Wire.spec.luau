--!strict

local Catalog = require("../../../src/shared/sim/Catalog")
local Types = require("../../../src/shared/sim/Types")
local Wire = require("../../../src/shared/net/Wire")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local content = simkit.content()
local wire = Wire.new(content)

-- One of every command, with every field.
local COMMANDS: { Types.Command } = {
	{ kind = "Place", typeId = "drill", floor = 3, x = 23, z = 0, rot = 3, tier = 2, config = 1 },
	-- A copy of a paused machine, or one from a saved factory.
	{ kind = "Place", typeId = "forge", floor = 1, x = 4, z = 5, rot = 0, tier = 1, config = 0, paused = true },
	{ kind = "Remove", id = 4294967295 },
	{ kind = "Move", id = 7, floor = 2, x = 5, z = 6, rot = 1 },
	{ kind = "SetTier", id = 70000, tier = 3 },
	{ kind = "Configure", id = 9, config = 65535 },
	{ kind = "UnlockFloor", floor = 2 },
	{ kind = "UnlockRecipe", recipeId = "alloys" },
	{ kind = "SetSpeed", permille = 1500 },
	{ kind = "Boost", buildingIds = { 1, 70000, 3 }, permille = 3000, untilTick = 123456 },
	{ kind = "SetNextVariant", drillId = 12, variant = "golden" },
	{ kind = "ClearItems" },
	{
		kind = "LoadLayout",
		buildings = {
			{ typeId = "belt", floor = 1, x = 0, z = 1, rot = 2, tier = 1, config = 0 },
			{ typeId = "sorter", floor = 2, x = 3, z = 4, rot = 0, tier = 3, config = 2 },
			{ typeId = "forge", floor = 1, x = 6, z = 6, rot = 1, tier = 2, config = 0, paused = true },
		},
	},
}

describe("pack and unpack", function()
	for _, command in COMMANDS do
		it(`keep a {command.kind} the same`, function()
			local packed = wire:pack(command)
			expect(packed).never.toBe(nil)
			expect(wire:unpack(packed :: any)).toEqual(command)
		end)
	end

	it("fill in what a Place leaves out", function()
		local packed: any = wire:pack({ kind = "Place", typeId = "belt", floor = 1, x = 2, z = 3, rot = 0 })
		expect(packed.tier).toBe(1)
		expect(packed.config).toBe(0)
	end)

	it("turn a filter into a config", function()
		local function configOf(filter: string): any
			local packed: any = wire:pack({ kind = "Configure", id = 1, filter = filter })
			return packed and packed.config
		end
		expect(configOf("coal")).toBe(2)
		expect(configOf("any_variant")).toBe(Catalog.ANY_VARIANT)
		expect(configOf("nonsense")).toBe(nil)
	end)

	it("give a filter the same meaning in the simulation", function()
		local place: any = { kind = "Place", typeId = "sorter", floor = 1, x = 4, z = 4, rot = 0, filter = "bar" }
		local sent = wire:unpack(wire:pack(place) :: any)
		local a, b = simkit.world(content, {}), simkit.world(content, {})
		a:apply(1, place)
		b:apply(1, sent :: any)
		a:step()
		b:step()
		expect(a:hash(1)).toBe(b:hash(1))
		expect(a:building(1, 1)).never.toBe(nil)
	end)

	it("refuse what can't be sent", function()
		local bad: { any } = {
			{ kind = "Place", typeId = "nonsense", floor = 1, x = 0, z = 0, rot = 0 },
			{ kind = "Place", typeId = "belt", floor = 1, x = -1, z = 0, rot = 0 },
			{ kind = "Place", typeId = "belt", floor = 1, x = 0.5, z = 0, rot = 0 },
			{ kind = "Place", typeId = "belt", floor = 1, x = 0, z = 256, rot = 0 },
			{ kind = "Place", typeId = "belt", floor = 1, x = 0, z = 0, rot = 4 },
			{ kind = "Place", typeId = "belt", floor = 1, x = 0, z = 0 / 0, rot = 0 },
			{ kind = "Place", typeId = "belt", floor = 1, x = "0", z = 0, rot = 0 },
			{ kind = "Remove", id = -1 },
			{ kind = "Remove" },
			{ kind = "SetNextVariant", drillId = 1, variant = "nonsense" },
			{ kind = "Boost", buildingIds = { 1, -2 }, permille = 2000, untilTick = 5 },
			{ kind = "Nonsense" },
		}
		for _, command in bad do
			expect(wire:pack(command)).toBe(nil)
		end
	end)

	it("refuse what isn't in the content", function()
		local function unpack(command: any): any
			return wire:unpack(command)
		end
		local place: any = { kind = "Place", typeIndex = 999, floor = 1, x = 0, z = 0, rot = 0, tier = 1, config = 0 }
		expect(unpack(place)).toBe(nil)
		expect(unpack({ kind = "SetNextVariant", drillId = 1, variant = 99 })).toBe(nil)
		expect(#unpack({ kind = "LoadLayout", buildings = { place } }).buildings).toBe(0)
	end)
end)

describe("packLayout", function()
	local layout: { Types.LayoutBuilding } = {
		{ typeId = "belt", floor = 1, x = 0, z = 0, rot = 0, tier = 1, config = 0 },
		{ typeId = "lift", floor = 3, x = 23, z = 23, rot = 3, tier = 3, config = 1 },
		{ typeId = "generator", floor = 2, x = 5, z = 9, rot = 1, tier = 1, config = 0 },
		{ typeId = "sorter", floor = 2, x = 8, z = 9, rot = 2, tier = 2, config = 0x8000 },
	}

	it("is undone by unpackLayout", function()
		expect(wire:unpackLayout(wire:packLayout(layout))).toEqual(layout)
		expect(wire:unpackLayout(wire:packLayout({}))).toEqual({})
	end)

	it("is small", function()
		expect(buffer.len(wire:packLayout(layout))).toBe(4 * 4 + 2 * 2)
	end)
end)

describe("a paused building", function()
	-- The server puts a saved factory back as Place commands that go through the wire (SimService.place), and sends
	-- a layout as LoadLayout and packLayout. A paused machine must still be paused at the end of each.
	local forge: Types.LayoutBuilding =
		{ typeId = "forge", floor = 1, x = 4, z = 4, rot = 0, tier = 1, config = 0, paused = true }

	it("stays paused through a Place", function()
		local place: any = table.clone(forge)
		place.kind = "Place"
		local sent: any = wire:unpack(wire:pack(place) :: any)
		expect(sent.paused).toBe(true)
		local world = simkit.world(content, {})
		world:apply(1, sent)
		world:step()
		expect((world:view(1, 1))).toBe("Paused")
	end)

	it("stays paused through a LoadLayout", function()
		local sent: any = wire:unpack(wire:pack({ kind = "LoadLayout", buildings = { forge } }) :: any)
		expect(sent.buildings[1].paused).toBe(true)
	end)

	it("stays paused through packLayout", function()
		expect(wire:unpackLayout(wire:packLayout({ forge }))[1].paused).toBe(true)
	end)
end)
