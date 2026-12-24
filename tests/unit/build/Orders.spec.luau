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

-- Builds that wait for the same snapshot are settled together, and Undo has to take back the last of them first.
describe("two builds on their way at once", function()
	-- Removes the Forge, puts a Belt where it was `gap` s later while `trouble` goes on, and undoes both.
	local function check(gap: number, trouble: (session: any, build: () -> ()) -> ()): { string }
		local session, orders, forge = start()
		local wrong: { string } = {}
		orders.refused:Connect(function(reason)
			table.insert(wrong, reason)
		end)
		session:run(8)
		trouble(session, function()
			orders.send({ { kind = "Remove", id = forge().id } })
			session:run(gap)
			orders.send({ { kind = "Place", typeId = "belt", floor = 1, x = 5, z = 5, rot = simkit.E } })
		end)
		session:run(8)
		if forge() == nil or forge().typeId ~= "belt" then
			table.insert(wrong, "the Belt isn't there")
		end
		orders.undo()
		session:run(4)
		if forge() ~= nil then
			table.insert(wrong, "the first undo didn't take the Belt")
		end
		orders.undo()
		session:run(4)
		if forge() == nil or forge().typeId ~= "forge" then
			table.insert(wrong, "the second undo didn't bring the Forge back")
		end
		return wrong
	end

	for _, gap in { 0.15, 0.3, 0.6 } do
		it(`are undone last one first after a server stop, {gap} s apart`, function()
			expect(check(gap, function(session, build)
				local heartbeat = session.heartbeat
				session.heartbeat = { Fire = function() end }
				session:run(1)
				build()
				session:run(1 - gap)
				session.heartbeat = heartbeat
				heartbeat:Fire(2)
			end)).toEqual({})
		end)

		for _, latency in { 0.4, 0.6, 1 } do
			it(`are undone last one first when messages suddenly take {latency} s, {gap} s apart`, function()
				expect(check(gap, function(session, build)
					session.options.latency = latency
					build()
				end)).toEqual({})
			end)
		end
	end
end)

-- What is on its way shows from the press on, so it must not go away until the player's copy of the factory has it.
describe("a pause on its way", function()
	-- Presses Pause, and runs for some seconds. Returns for how long the card didn't show what was pressed.
	local function press(session: any, orders: any, id: number, seconds: number): number
		local pressed = orders.togglePause(id)
		local wrong = 0
		session:run(seconds, function()
			if orders.isPaused(id) ~= pressed then
				wrong += 1 / 60
			end
		end)
		return wrong
	end

	it("stays when messages suddenly take longer", function()
		local wrong = {}
		for _, latency in { 0.4, 0.6, 1 } do
			local session, orders, forge = start()
			local id = forge().id
			for i = 1, 8 do
				session.options.latency = latency
				local missing = press(session, orders, id, 6)
				if missing > 0 then
					table.insert(wrong, `press {i} at {latency} s was gone for {missing} s`)
				end
				-- Until it plays close behind the server again.
				session.options.latency = 0.1
				session:run(100)
			end
			expect(orders.isPaused(id)).toBe(forge().paused)
			expect(orders.owed()).toBe(0)
		end
		expect(wrong).toEqual({})
	end)

	it("stays when the server stops for 2 s, whenever it is pressed", function()
		local wrong = {}
		local session, orders, forge = start()
		local id = forge().id
		for i = 0, 11 do
			session:run(10 + i / 7)
			local heartbeat = session.heartbeat
			session.heartbeat = { Fire = function() end }
			local before = 2 * i / 11
			session:run(before)
			local missing = press(session, orders, id, 2 - before)
			session.heartbeat = heartbeat
			heartbeat:Fire(2)
			local pressed = orders.isPaused(id)
			session:run(3, function()
				if orders.isPaused(id) ~= pressed then
					missing += 1 / 60
				end
			end)
			if missing > 0 then
				table.insert(wrong, `pressed {before} s into the stop, it was gone for {missing} s`)
			end
			expect(forge().paused).toBe(pressed)
		end
		expect(wrong).toEqual({})
	end)
end)
