--!strict
-- Undo when things don't go one at a time: two changes at once, something built in the way since, and a Recore.

local harness = require("../../harness")
local kit = require("./kit")
local place = require("../../place")
local simkit = require("../../simkit")

local History = place.load("src/client/build/History")
local Preview = place.load("src/client/build/Preview")

local describe, it, expect = harness.describe, harness.it, harness.expect
local E, S = kit.E, kit.S

-- What a client draws, and what its screen says. Neither matters to what is sent.
local STUBS = {
	["src/client/factory/FactoryView.luau"] = {
		foresee = function()
			return function() end
		end,
	},
	["src/client/state/Store.luau"] = {
		upgrades = function()
			return {}
		end,
	},
}

local function start(): any
	local session = place.start({ latency = 0.05, clientStubs = STUBS })
	local player = session:join()
	session:run(1)
	local sim = session.server("src/server/sim/SimService")
	local self = { session = session, sim = sim, orders = player.client("src/client/build/Orders"), nothingLeft = 0 }
	self.orders.nothingToUndo:Connect(function()
		self.nothingLeft += 1
	end)
	function self.put(typeId: string, x: number, z: number)
		self.orders.send({ { kind = "Place", typeId = typeId, floor = 1, x = x, z = z, rot = S } })
	end
	function self.at(x: number, z: number): any
		return sim.world():buildingAt(1, 1, x, z)
	end
	function self.has(x: number, z: number): boolean
		return self.at(x, z) ~= nil
	end
	function self.undo()
		self.orders.undo()
		session:run(1)
	end
	return self
end

describe("Undo", function()
	it("undoes the later of two buildings placed in the same moment first", function()
		local game = start()
		game.put("belt", 3, 3)
		game.put("belt", 8, 3)
		game.session:run(1)
		game.undo()
		expect(game.has(3, 3)).toBe(true)
		expect(game.has(8, 3)).toBe(false)
		game.undo()
		expect(game.has(3, 3)).toBe(false)
	end)

	it("takes back both of two quick upgrades", function()
		local game = start()
		game.put("forge", 5, 5)
		game.session:run(1)
		local id = game.at(5, 5).id
		game.orders.send({ { kind = "SetTier", id = id, tier = 2 } })
		game.orders.send({ { kind = "SetTier", id = id, tier = 3 } })
		game.session:run(1)
		expect(game.at(5, 5).tier).toBe(3)
		game.undo()
		expect(game.at(5, 5).tier).toBe(2)
		game.undo()
		expect(game.at(5, 5).tier).toBe(1)
	end)

	it("goes on to the step before when something else now stands where a building was", function()
		local game = start()
		game.put("belt", 3, 3)
		game.put("forge", 5, 5)
		game.session:run(1)
		game.orders.send({ { kind = "Remove", id = game.at(5, 5).id } })
		game.session:run(1)
		-- As building the floor again from its blueprint does, which is no step of the player's to undo.
		expect(#game.sim.place(1, { simkit.put("forge", 5, 5, simkit.S) })).toBe(0)
		game.session:run(1)
		local refused = {}
		game.orders.refused:Connect(function(reason)
			table.insert(refused, reason)
		end)
		game.undo()
		expect(refused).toEqual({})
		expect(game.has(5, 5)).toBe(false)
		expect(game.has(3, 3)).toBe(true)
		game.undo()
		expect(game.has(3, 3)).toBe(false)
	end)

	it("doesn't bring back anything from before a Recore", function()
		local game = start()
		game.session.plots.unlockFloor(1, 2)
		game.put("forge", 5, 5)
		game.session:run(1)
		game.orders.send({ { kind = "Remove", id = game.at(5, 5).id } })
		game.session:run(1)
		game.sim.resetPlot(1)
		game.session:run(1)
		game.undo()
		expect(game.has(5, 5)).toBe(false)
		expect(game.nothingLeft).toBe(1)
	end)

	it("forgets a change that was on its way when the Recore came", function()
		local game = start()
		game.session.plots.unlockFloor(1, 2)
		game.put("forge", 5, 5)
		game.session:run(1)
		local id = game.at(5, 5).id
		game.orders.send({ { kind = "Remove", id = id } })
		-- The server has agreed to it, and hasn't answered yet.
		game.session:run(0.08)
		game.sim.resetPlot(1)
		game.session:run(2)
		game.undo()
		expect(game.has(5, 5)).toBe(false)
		expect(game.nothingLeft).toBe(1)
		game.put("belt", 5, 5)
		game.session:run(1)
		game.undo()
		expect(game.has(5, 5)).toBe(false)
	end)
end)

describe("History.undo", function()
	it("leaves out moving a building back to where another now stands", function()
		local world = kit.world({ { "forge", 4, 4, S }, { "belt", 10, 10, E } })
		local id = world:buildingAt(1, 1, 4, 4).id
		local step = History.run(Preview.new(world, 1), {
			{ kind = "Move", id = id, floor = 1, x = 14, z = 4, rot = S },
			{ kind = "Remove", id = world:buildingAt(1, 1, 10, 10).id },
		})
		kit.apply(world, {
			{ kind = "Move", id = id, floor = 1, x = 14, z = 4, rot = S },
			{ kind = "Remove", id = world:buildingAt(1, 1, 10, 10).id },
			{ kind = "Place", typeId = "belt", floor = 1, x = 5, z = 5, rot = E },
		})
		kit.apply(world, History.undo(step, Preview.new(world, 1)))
		expect(kit.built(world)).toEqual({ "belt 1 10 10 1 1", "belt 1 5 5 1 1", "forge 1 14 4 2 1" })
	end)

	it("puts back what a moved building took up", function()
		local world = kit.world({ { "forge", 4, 4, S }, { "belt", 10, 10, E } })
		local before = kit.built(world)
		local commands = {
			{ kind = "Remove", id = world:buildingAt(1, 1, 10, 10).id },
			{ kind = "Move", id = world:buildingAt(1, 1, 4, 4).id, floor = 1, x = 10, z = 10, rot = S },
		}
		local step = History.run(Preview.new(world, 1), commands)
		kit.apply(world, commands)
		kit.apply(world, History.undo(step, Preview.new(world, 1)))
		expect(kit.built(world)).toEqual(before)
	end)
end)
