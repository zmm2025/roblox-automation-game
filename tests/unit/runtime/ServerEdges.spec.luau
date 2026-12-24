--!strict
-- The edges of small server and network helpers: copying a save, what a draft says is there, which commands a player
-- may send, and what a machine is making.

local Content = require("../../../src/shared/content/Content")
local Grid = require("../../../src/shared/sim/Grid")
local Sim = require("../../../src/shared/sim/Sim")
local Wire = require("../../../src/shared/net/Wire")
local harness = require("../../harness")
local place = require("../../place")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local Draft = place.load("src/server/sim/Draft")
local SaveShape = place.load("src/server/save/SaveShape")

local N, S = simkit.N, simkit.S
local put = simkit.put

describe("SaveShape.copy", function()
	it("gives back what isn't a table as it is", function()
		for _, value in { 5, "text", true, false } :: { any } do
			expect(SaveShape.copy(value)).toBe(value)
		end
		expect(SaveShape.copy(nil)).toBe(nil)
	end)

	it("copies every level, so that changing the copy leaves the save alone", function()
		local building: { any } = { "belt", 1, 1, 0, 1 }
		local saved = { wallet = { cash = 5 }, factory = { { building } } }
		local copied = SaveShape.copy(saved)
		expect(copied).toEqual(saved)
		copied.wallet.cash = 9
		copied.factory[1][1][2] = 4
		expect(saved.wallet.cash).toBe(5)
		expect(saved.factory[1][1][2]).toBe(1)
	end)

	it("copies a new player's whole save", function()
		local blank = SaveShape.blank()
		expect(SaveShape.copy(blank)).toEqual(blank)
	end)
end)

describe("Draft.building", function()
	local function draftOf(): (any, any)
		local world = simkit.world(simkit.content({ { x = 2, z = 9, item = "ore" } }, 2), {
			put("belt", 5, 5, N),
			put("drill", 2, 9, S),
		})
		return Draft.new(world, 1, 500), world
	end

	it("is what the world has until the draft changes it", function()
		local draft, world = draftOf()
		local id = simkit.id(world, 5, 5)
		expect(draft:building(id)).toEqual(world:building(1, id))
	end)

	it("is nil for an id that was never used, or below 1", function()
		local draft = draftOf()
		expect(draft:building(99)).toBe(nil)
		expect(draft:building(0)).toBe(nil)
		expect(draft:building(-1)).toBe(nil)
	end)

	it("is nil once the draft removes it, and back after a rollback", function()
		local draft, world = draftOf()
		local id = simkit.id(world, 5, 5)
		local mark = draft:mark()
		expect((draft:try({ kind = "Remove", id = id }))).toBe(true)
		expect(draft:building(id)).toBe(nil)
		draft:rollback(mark)
		expect(draft:building(id) ~= nil).toBe(true)
	end)

	it("follows a move in the draft", function()
		local draft, world = draftOf()
		local id = simkit.id(world, 5, 5)
		expect((draft:try({ kind = "Move", id = id, floor = 1, x = 7, z = 7, rot = N }))).toBe(true)
		local moved = draft:building(id)
		expect(moved.x).toBe(7)
		expect(moved.z).toBe(7)
		expect((world:building(1, id) :: any).x).toBe(5)
	end)
end)

describe("a floor bought in the draft", function()
	it("can be built on right up to its Core, but not on it", function()
		local content = simkit.content({}, 2)
		local core = content.core
		local world = Sim.new(content)
		world:addPlot(1, 1)
		local draft = Draft.new(world, 1, 500)
		local function reasonAt(x: number, z: number): string
			local mark = draft:mark()
			local _, reason = draft:try({ kind = "Place", typeId = "belt", floor = 2, x = x, z = z, rot = N })
			draft:rollback(mark)
			return reason
		end
		expect(reasonAt(core.x - 1, core.z)).toBe("FloorLocked")
		expect((draft:try({ kind = "UnlockFloor", floor = 2 }))).toBe(true)
		for x = core.x - 1, core.x + core.width do
			for z = core.z - 1, core.z + core.depth do
				local inside = x >= core.x and x < core.x + core.width and z >= core.z and z < core.z + core.depth
				if Grid.inBounds(x, z) then
					expect(reasonAt(x, z)).toBe(if inside then "Occupied" else "Ok")
				end
			end
		end
	end)
end)

describe("Wire.isForPlayers", function()
	it("lets players send only building commands", function()
		for _, kind in { "Place", "Remove", "Move", "SetTier", "Configure", "ClearBelt", "Pause" } do
			expect(Wire.isForPlayers(kind)).toBe(true)
		end
		for _, kind in
			{
				"UnlockFloor",
				"UnlockRecipe",
				"SetSpeed",
				"Boost",
				"SetNextVariant",
				"ClearItems",
				"LoadLayout",
				"nothing",
				"",
			}
		do
			expect(Wire.isForPlayers(kind)).toBe(false)
		end
	end)

	it("packs nothing for a command it doesn't know", function()
		local wire = Wire.new(Content)
		expect(wire:pack({ kind = "NoSuch" } :: any)).toBe(nil)
	end)
end)

describe("World.making", function()
	it("is what a machine is making, and what it made last once it stops", function()
		local world = simkit.world(simkit.content({ { x = 2, z = 9, item = "ore" } }), {
			put("drill", 2, 9, S),
			put("forge", 2, 11, S),
		})
		local forge = simkit.id(world, 2, 11)
		expect(world:making(1, forge)).toBe(nil)
		simkit.steps(world, 60)
		expect(world:making(1, forge)).toBe("bar")
	end)

	it("is nil for what isn't a machine, and for an id that isn't there", function()
		local world = simkit.world(simkit.content(), { put("belt", 5, 5, N) })
		expect(world:making(1, simkit.id(world, 5, 5))).toBe(nil)
		expect(world:making(1, 99)).toBe(nil)
	end)

	it("is nil on a new world", function()
		local world = Sim.new(simkit.content())
		world:addPlot(1, 1)
		expect(world:making(1, 1)).toBe(nil)
	end)
end)
