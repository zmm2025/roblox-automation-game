--!strict
-- What a player asks for, from the press to the server and back, with the time that takes.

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
