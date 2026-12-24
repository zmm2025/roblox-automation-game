--!strict
-- What a player asks for, from the press to the server and back, with the time that takes.

local Content = require("../../../src/shared/content/Content")
local Prices = require("../../../src/shared/rules/Prices")
local harness = require("../../harness")
local place = require("../../place")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect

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

-- A player with one running Forge, whose messages take a tenth of a second each way.
local function start(): (any, any, () -> any)
	local session = place.start({ latency = 0.1, clientStubs = STUBS })
	local player = session:join()
	session:run(1)
	local sim = session.server("src/server/sim/SimService")
	expect(#sim.place(1, { simkit.put("forge", 5, 5, simkit.W) })).toBe(0)
	session:run(1)
	local function forge(): any
		return sim.world():buildingAt(1, 1, 5, 5)
	end
	return session, player.client("src/client/build/Orders"), forge
end

describe("Orders", function()
	it("undoes a removal to paused when the Pause button was pressed just before", function()
		local session, orders, forge = start()
		local id = forge().id
		expect(orders.togglePause(id)).toBe(true)
		orders.send({ { kind = "Remove", id = id } })
		orders.undo()
		session:run(2)
		expect(forge().id).never.toBe(id)
		expect(forge().paused).toBe(true)
	end)

	it("keeps the pause pressed between an upgrade and its undo", function()
		local session, orders, forge = start()
		local id = forge().id
		orders.send({ { kind = "SetTier", id = id, tier = 2 } })
		session:run(1)
		orders.togglePause(id)
		orders.undo()
		session:run(2)
		expect(forge().tier).toBe(1)
		expect(forge().paused).toBe(true)
	end)

	it("sets a machine going again when Pause is pressed twice before the server answers", function()
		local session, orders, forge = start()
		local id = forge().id
		expect(orders.togglePause(id)).toBe(true)
		expect(orders.isPaused(id)).toBe(true)
		expect(orders.togglePause(id)).toBe(false)
		session:run(1)
		expect(forge().paused).toBe(false)
		expect(orders.isPaused(id)).toBe(false)
	end)

	it("doesn't count a pause as something to undo, however many there are", function()
		local session, orders, forge = start()
		orders.send({ { kind = "Remove", id = forge().id } })
		session:run(1)
		expect(forge()).toBe(nil)
		orders.undo()
		session:run(1)
		orders.send({ { kind = "SetTier", id = forge().id, tier = 2 } })
		session:run(1)
		local edited = orders.lastEdit
		for _ = 1, 40 do
			orders.togglePause(forge().id)
			session:run(0.5)
		end
		expect(orders.lastEdit).toBe(edited)
		expect(forge().tier).toBe(2)
		orders.undo()
		session:run(1)
		expect(forge().tier).toBe(1)
	end)
end)

describe("builds the server does on the same tick", function()
	it("are undone last one first", function()
		local session, orders, forge = start()
		local id = forge().id
		orders.send({ { kind = "SetTier", id = id, tier = 2 } })
		orders.send({ { kind = "Remove", id = id } })
		session:run(1)
		expect(forge()).toBe(nil)
		orders.undo()
		session:run(1)
		expect(forge().tier).toBe(2)
		orders.undo()
		session:run(1)
		expect(forge().tier).toBe(1)
	end)
end)

describe("a build request that is never answered", function()
	-- A player with some cash, what their client foresees at the moment, and a way to hold back what it sends.
	local function begin(): any
		local ghosts = { count = 0 }
		local session = place.start({
			latency = 0.1,
			play = true,
			clientStubs = {
				["src/client/state/Store.luau"] = STUBS["src/client/state/Store.luau"],
				["src/client/factory/FactoryView.luau"] = {
					foresee = function()
						ghosts.count += 1
						return function()
							ghosts.count -= 1
						end
					end,
				},
			},
		})
		local player = session:join()
		session:run(1)
		local data = session.server("src/server/play/PlayerData").get(player)
		data.progress.buildings.belt = true
		data.progress.buildings.drill = true
		local wallet = data.wallet
		wallet.cash = 1000
		local handlers = session.toServer.handlers
		local held: { any } = {}
		local orders = player.client("src/client/build/Orders")
		local refused: { string } = {}
		orders.refused:Connect(function(reason)
			table.insert(refused, reason)
		end)
		return {
			session = session,
			player = player,
			orders = orders,
			wallet = wallet,
			ghosts = ghosts,
			refused = refused,
			-- Until let go, nothing the client sends gets there.
			hold = function()
				session.toServer.handlers = {
					function(...)
						table.insert(held, table.pack(...))
					end,
				}
			end,
			letGo = function(deliver: boolean)
				session.toServer.handlers = handlers
				for _, message in held do
					if deliver then
						session.toServer:Fire(table.unpack(message, 1, message.n))
					end
				end
				table.clear(held)
			end,
			built = function(): { any }
				return session.server("src/server/sim/SimService").layout(1)
			end,
		}
	end

	local node = Content.floors[1].nodes[1]
	local DRILL = { kind = "Place", typeId = "drill", floor = 1, x = node.x, z = node.z, rot = 1 }

	local function belt(x: number): any
		return { kind = "Place", typeId = "belt", floor = 1, x = x, z = 22, rot = 1 }
	end

	it("is given up after ten seconds, and Undo works again", function()
		local game = begin()
		local session, orders = game.session, game.orders
		orders.send({ belt(2) })
		session:run(1)
		game.hold()
		orders.send({ DRILL })
		session:run(1)
		game.letGo(false)
		expect(game.ghosts.count).toBe(1)
		expect(orders.owed() > 0).toBe(true)
		orders.undo()
		session:run(7)
		expect(game.refused).toEqual({})
		session:run(4)
		expect(game.refused).toEqual({ "NoAnswer" })
		expect(game.ghosts.count).toBe(0)
		expect(orders.owed()).toBe(0)
		expect(#game.built()).toBe(1)
		orders.undo()
		session:run(1)
		expect(#game.built()).toBe(0)
		-- The plot was fetched again, once.
		session:run(5)
		local stats = game.player.client("src/client/sim/SimClient").stats()
		expect(stats.resyncs).toBe(1)
		expect(stats.plots[1].mismatches).toBe(0)
	end)

	it("is built and paid for once when the server only had it late", function()
		local game = begin()
		local session, orders = game.session, game.orders
		local cash = game.wallet.cash
		game.hold()
		orders.send({ DRILL })
		session:run(12)
		expect(game.refused).toEqual({ "NoAnswer" })
		-- The player tries again, and then both get there.
		orders.send({ DRILL })
		session:run(1)
		game.letGo(true)
		session:run(3)
		expect(#game.built()).toBe(1)
		expect(cash - game.wallet.cash).toBe(Prices.place("drill", 1, 0))
		expect(game.ghosts.count).toBe(0)
		expect(orders.owed()).toBe(0)
		local client = game.player.client("src/client/sim/SimClient")
		expect(#client.layout(1)).toBe(1)
	end)

	-- Where the plot's belts are, along x.
	local function belts(game: any): { number }
		local found = {}
		for _, building in game.built() do
			table.insert(found, building.x)
		end
		table.sort(found)
		return found
	end

	it("can be undone when the server did it late", function()
		local game = begin()
		local session, orders = game.session, game.orders
		orders.send({ belt(2) })
		session:run(1)
		game.hold()
		orders.send({ belt(3) })
		session:run(10.5)
		expect(game.refused).toEqual({ "NoAnswer" })
		game.letGo(true)
		session:run(1)
		expect(belts(game)).toEqual({ 2, 3 })
		orders.undo()
		session:run(1)
		expect(belts(game)).toEqual({ 2 })
		orders.undo()
		session:run(1)
		expect(belts(game)).toEqual({})
	end)

	it("goes on the undo list in the order the server did things", function()
		local game = begin()
		local session, orders = game.session, game.orders
		game.hold()
		orders.send({ belt(2) })
		session:run(10.5)
		-- Two more are on their way, and then the server gets all three.
		orders.send({ belt(3) })
		orders.send({ belt(4) })
		session:run(1)
		game.letGo(true)
		session:run(1)
		expect(belts(game)).toEqual({ 2, 3, 4 })
		for left = 2, 0, -1 do
			orders.undo()
			session:run(1)
			expect(#belts(game)).toBe(left)
			expect(belts(game)[left]).toBe(if left > 0 then left + 1 else nil)
		end
	end)

	it("doesn't leave Undo stuck when it was an undo that the server did late", function()
		-- Pressed again after it shows, and before.
		for _, isEager in { false, true } do
			local game = begin()
			local session, orders = game.session, game.orders
			local sim = session.server("src/server/sim/SimService")
			orders.send({ belt(2) })
			session:run(1)
			orders.send({ belt(3) })
			session:run(1)
			orders.send({ { kind = "Remove", id = sim.world():buildingAt(1, 1, 3, 22).id } })
			session:run(1)
			expect(belts(game)).toEqual({ 2 })
			game.hold()
			orders.undo()
			session:run(10.5)
			expect(game.refused).toEqual({ "NoAnswer" })
			if isEager then
				orders.undo()
				session:run(0.5)
			end
			game.letGo(true)
			session:run(1)
			expect(belts(game)).toEqual({ 2, 3 })
			-- Goes on to the steps before.
			orders.undo()
			session:run(1)
			expect(belts(game)).toEqual({ 2 })
			orders.undo()
			session:run(1)
			expect(belts(game)).toEqual({})
			expect(game.ghosts.count).toBe(0)
			expect(orders.owed()).toBe(0)
		end
	end)

	it("is no step to undo when it was asked for before a Recore, whether a build or an undo", function()
		for _, isUndo in { false, true } do
			local game = begin()
			local session, orders = game.session, game.orders
			local sim = session.server("src/server/sim/SimService")
			session.plots.unlockFloor(1, 2)
			local nothingLeft = 0
			orders.nothingToUndo:Connect(function()
				nothingLeft += 1
			end)
			if isUndo then
				orders.send({ belt(2) })
				session:run(1)
				orders.send({ { kind = "Remove", id = sim.world():buildingAt(1, 1, 2, 22).id } })
				session:run(1)
			end
			game.hold()
			if isUndo then
				orders.undo()
			else
				orders.send({ belt(2) })
			end
			session:run(10.5)
			expect(game.refused).toEqual({ "NoAnswer" })
			sim.resetPlot(1)
			session:run(1)
			game.letGo(true)
			session:run(1)
			-- The server did it on the new plot.
			expect(belts(game)).toEqual({ 2 })
			orders.undo()
			session:run(1)
			expect(belts(game)).toEqual({ 2 })
			expect(nothingLeft).toBe(1)
			-- What is done after it can be undone as ever.
			orders.send({ belt(3) })
			session:run(1)
			orders.undo()
			session:run(1)
			expect(belts(game)).toEqual({ 2 })
			expect(game.ghosts.count).toBe(0)
			expect(orders.owed()).toBe(0)
		end
	end)

	it("isn't given up while nothing at all comes from the server", function()
		local game = begin()
		local session, orders = game.session, game.orders
		game.hold()
		orders.send({ DRILL })
		session:run(0.5)
		local ends = session.toClient[game.player]
		session.toClient[game.player] = nil
		session:run(40)
		expect(game.refused).toEqual({})
		session.toClient[game.player] = ends
		game.letGo(true)
		session:run(3)
		expect(game.refused).toEqual({})
		expect(#game.built()).toBe(1)
		expect(game.ghosts.count).toBe(0)
	end)
end)
