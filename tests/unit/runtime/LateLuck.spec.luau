--!strict
-- What a client's copy of a plot does when the luck of a tick comes late, or never.

local harness = require("../../harness")
local place = require("../../place")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local S = simkit.S
local put = simkit.put

local SIM_SERVICE = "src/server/sim/SimService"
local SIM_CLIENT = "src/client/sim/SimClient"

local Sim = place.load("src/shared/sim/Sim")
local Mirror = place.load("src/client/sim/Mirror")
local SyncConfig = place.load("src/shared/net/SyncConfig")

local PLOT = 1
local LINE = { put("drill", 11, 16, S, { tier = 3 }), put("cracker", 12, 18, S), put("portal", 12, 20, S) }

-- What the server sends of a tick.
type Tick = { luck: number?, hash: number }

-- A server's plot and a copy that starts from it. `tick` runs one on the server, whose own ticks are 100 behind the
-- plot's.
local function begin(tier: number?): any
	local content = simkit.content({ { x = 11, z = 16, item = "geode" } })
	local server, client = Sim.new(content, true), Sim.new(content, true)
	server:addPlot(PLOT, 3)
	local layout: { any } = table.clone(LINE)
	layout[2] = put("cracker", 12, 18, S, { tier = tier or 1 })
	server:apply(PLOT, { kind = "LoadLayout", buildings = layout })
	for tick = 1, 100 do
		server:step(tick * 7_919)
	end
	local mirror = Mirror.new(client, PLOT, { ticked = function() end, loaded = function() end })
	mirror:hearSnapshot(0, server:snapshot(PLOT))
	local now = 0
	return {
		server = server,
		client = client,
		mirror = mirror,
		tick = function(): Tick
			now += 1
			local luck = simkit.rng(now * 31 + 5)(0, 2 ^ 31 - 2)
			server:step(luck)
			return { luck = if server:hasRolled(PLOT) then luck else nil, hash = server:hash(PLOT) }
		end,
		cracker = function(): any
			return client.plots[PLOT].byId[client:buildingAt(PLOT, 1, 12, 18).id].station
		end,
	}
end

-- Runs a copy to `last`, with the luck of each tick `late` ticks after it was run, or before that with -1. Then the rest
-- comes, and it has to be right. Returns how many ticks it was behind, added up.
local function play(set: any, late: number, last: number): number
	local mirror = set.mirror
	local due: { [number]: Tick } = {}
	local waited = 0
	for tick = 1, last do
		local sent = set.tick()
		due[tick] = sent
		if late < 0 and sent.luck then
			mirror:hearLuck(tick, sent.luck)
		end
		mirror:hearHash(tick, sent.hash)
		mirror:advance(tick)
		waited += tick - mirror.tick
		local old = due[tick - late]
		if late >= 0 and old and old.luck then
			mirror:hearLuck(tick - late, old.luck)
		end
	end
	for tick = last - late + 1, last do
		local sent = due[tick]
		if late >= 0 and sent.luck then
			mirror:hearLuck(tick, sent.luck)
		end
	end
	expect(set.client:hash(PLOT)).toBe(due[last].hash)
	return waited
end

describe("a tick's luck", function()
	it("comes in time as a rule, and every copy is right on every tick", function()
		local set = begin()
		expect(play(set, -1, 600)).toBe(0)
		expect(set.mirror.matches).toBe(600)
		expect(set.mirror.outOfStep).toBe(false)
	end)

	it("may be late by as long as a craft takes, and nothing shows", function()
		-- A craft takes 10 ticks.
		for _, late in { 0, 1, 4, 8 } do
			local set = begin()
			expect(play(set, late, 600)).toBe(0)
			local mirror = set.mirror
			expect(mirror.mismatches).toBe(0)
			expect(mirror.outOfStep).toBe(false)
			expect(mirror.matches > 60).toBe(true)
		end
	end)

	it("is waited for when it is later than that, and then the copy catches up", function()
		local set = begin(3)
		local mirror = set.mirror
		-- Three ticks a craft, and nothing comes for a while.
		local missed: { Tick } = {}
		for tick = 1, 8 do
			missed[tick] = set.tick()
			mirror:advance(tick)
		end
		local stoppedAt = mirror.tick
		expect(stoppedAt < 8).toBe(true)
		expect(set.client:needsLuck(PLOT)).toBe(true)
		expect(mirror.outOfStep).toBe(false)
		for tick, sent in missed do
			if sent.luck then
				mirror:hearLuck(tick, sent.luck)
			end
		end
		for _ = 1, 10 do
			mirror:advance(8)
		end
		expect(mirror.tick).toBe(8)
		expect(set.client:hash(PLOT)).toBe(missed[8].hash)
		expect(mirror.outOfStep).toBe(false)
	end)

	it("is guessed after a second, so that a factory never stands still for long", function()
		local set = begin(3)
		local mirror = set.mirror
		local most = 0
		for tick = 1, 60 do
			set.tick()
			mirror:advance(tick)
			most = math.max(most, tick - mirror.tick)
		end
		expect(most).toBe(SyncConfig.LUCK_TICKS)
		expect(mirror.tick).toBe(60)
		-- It is fetched again.
		expect(mirror.outOfStep).toBe(true)
		mirror:hearSnapshot(60, set.server:snapshot(PLOT))
		expect(set.client:hasGuessed(PLOT)).toBe(false)
		expect(mirror.outOfStep).toBe(false)
	end)

	it("isn't waited for once the server has gone past its tick without it", function()
		local set = begin(3)
		local mirror = set.mirror
		for tick = 1, 6 do
			set.tick()
			mirror:advance(tick)
		end
		expect(mirror.tick < 6).toBe(true)
		mirror:hearCommands(7, {})
		mirror:advance(6)
		expect(mirror.outOfStep).toBe(true)
		mirror:advance(6)
		mirror:advance(6)
		expect(mirror.tick).toBe(6)
	end)

	-- Runs a copy until its next tick waits for luck. Returns the last tick it ran, and what the server sent of each.
	local function hold(set: any): (number, { Tick })
		local mirror = set.mirror
		local sent: { Tick } = {}
		for tick = 1, 8 do
			sent[tick] = set.tick()
			mirror:advance(tick)
		end
		expect(mirror.tick < 8).toBe(true)
		expect(mirror.outOfStep).toBe(false)
		return mirror.tick, sent
	end

	it("holds back the ticks after it, which count as run only once they are", function()
		local set = begin(3)
		local mirror = set.mirror
		local at, sent = hold(set)
		local drill = set.client:buildingAt(PLOT, 1, 11, 16).id
		local function expectPaused(paused: boolean)
			expect(mirror:hasRun(at + 1)).toBe(paused)
			expect(set.client:building(PLOT, drill).paused).toBe(paused)
		end
		for _ = 1, 5 do
			mirror:advance(8)
			expect(mirror.tick).toBe(at)
			expectPaused(false)
		end
		-- It all comes at once, in the order it was sent, and a frame goes by before the plot runs on.
		for tick = 1, at do
			if sent[tick].luck then
				mirror:hearLuck(tick, sent[tick].luck :: number)
			end
		end
		mirror:hearCommands(at + 1, { { kind = "Pause", id = drill, paused = true } })
		expectPaused(false)
		mirror:advance(at + 1)
		expect(mirror.tick).toBe(at + 1)
		expectPaused(true)
		expect(mirror.outOfStep).toBe(false)
	end)

	it("is forgotten along with the ticks that ran, when a snapshot brings the rolls", function()
		local set = begin(3)
		local mirror = set.mirror
		mirror:hearCommands(1, { { kind = "SetSpeed", permille = 1000 } })
		local at = hold(set)
		expect(mirror.ran[1]).toBe(true)
		-- The server's plot at the end of tick 8, which it is as far as.
		mirror:hearSnapshot(8, set.server:snapshot(PLOT))
		mirror:advance(at + 1)
		-- With that on its way there is nothing left to wait for.
		expect(mirror.tick).toBe(at + 1)
		mirror:hearLuck(9, 1)
		for _ = 1, 5 do
			mirror:advance(8)
		end
		expect(mirror.tick).toBe(8)
		expect(mirror.outOfStep).toBe(false)
		expect(mirror.ran).toEqual({})
		-- What is for later stays.
		expect(mirror.lucks).toEqual({ [9] = 1 })
		expect(set.client:firstOpen(PLOT)).toBe(nil)
		expect(set.client:hash(PLOT)).toBe(set.server:hash(PLOT))
		-- What the server did on every tick up to the snapshot's is in it.
		expect(mirror:hasRun(at + 1)).toBe(true)
		expect(mirror:hasRun(8)).toBe(true)
		expect(mirror:hasRun(9)).toBe(false)
	end)

	-- A plot whose cracker starts and ends a craft within one tick. With `jammed` it has nowhere to put its gems.
	local function quick(jammed: boolean?): any
		local set = begin(3)
		local server = set.server
		local function idOf(x: number, z: number): number
			return server:buildingAt(PLOT, 1, x, z).id
		end
		local ids = { idOf(11, 16), idOf(12, 18) }
		server:apply(PLOT, { kind = "Boost", buildingIds = ids, permille = 3000, untilTick = 100_000 })
		if jammed then
			server:apply(PLOT, { kind = "Remove", id = idOf(12, 20) })
		end
		for tick = 1, 60 do
			server:step(tick * 104_729)
		end
		set.mirror:hearSnapshot(0, server:snapshot(PLOT))
		return set
	end

	it("is waited for before the tick itself, when a craft starts and ends on it", function()
		local set = quick()
		local mirror, waits = set.mirror, 0
		for tick = 1, 60 do
			local sent = set.tick()
			for _ = 1, 3 do
				mirror:advance(tick)
			end
			-- It ran on without its luck only if nothing was rolled.
			expect(mirror.tick).toBe(if sent.luck then tick - 1 else tick)
			if sent.luck then
				waits += 1
				mirror:hearLuck(tick, sent.luck)
				mirror:advance(tick)
			end
			expect(set.client:hash(PLOT)).toBe(sent.hash)
		end
		expect(waits > 20).toBe(true)
		expect(mirror.outOfStep).toBe(false)
	end)

	it("isn't waited for by a quick cracker with no room for what it makes", function()
		local set = quick(true)
		for tick = 1, 60 do
			expect(set.tick().luck).toBe(nil)
			set.mirror:advance(tick)
			expect(set.mirror.tick).toBe(tick)
		end
		expect(set.mirror.outOfStep).toBe(false)
	end)

	it("isn't waited for by a quick cracker once there are commands for the tick, which may have stopped it", function()
		local set = quick()
		local mirror, server = set.mirror, set.server
		local at = 0
		repeat
			at += 1
			local sent = set.tick()
			mirror:advance(at)
			if mirror.tick == at then
				continue
			end
			mirror:hearLuck(at, sent.luck)
			mirror:advance(at)
		until server.plots[PLOT].byId[server:buildingAt(PLOT, 1, 12, 18).id].station.inN > 0
		local pause = { kind = "Pause", id = server:buildingAt(PLOT, 1, 12, 18).id, paused = true }
		server:apply(PLOT, pause)
		expect(set.tick().luck).toBe(nil)
		mirror:advance(at + 1)
		expect(mirror.tick).toBe(at)
		mirror:hearCommands(at + 1, { pause })
		mirror:advance(at + 1)
		expect(mirror.tick).toBe(at + 1)
		expect(mirror.outOfStep).toBe(false)
		expect(set.client:hash(PLOT)).toBe(server:hash(PLOT))
	end)

	-- Two quick crackers a plot, each at the start of a wandering line of slow belts, splitters and bridges. What the next
	-- tick needs is known from running it on a copy.
	it(
		"is waited for before a tick only if something is rolled on it, whatever is in front of a quick cracker",
		function()
			local content = simkit.content({ { x = 11, z = 11, item = "geode" }, { x = 15, z = 11, item = "geode" } })
			local LANES = { "belt", "belt", "belt", "belt", "splitter", "bridge" }
			local seen, missed, needless = 0, 0, 0
			for seed = 1, 20 do
				local rng = simkit.rng(seed * 7_919)
				local world, copy = Sim.new(content, true), Sim.new(content, true)
				world:addPlot(PLOT, seed)
				local function add(typeId: string, x: number, z: number, rot: number, tier: number?)
					local command = { kind = "Place", typeId = typeId, floor = 1, x = x, z = z, rot = rot, tier = tier }
					world:apply(PLOT, command)
				end
				for _, x in { 11, 15 } do
					add("drill", x, 11, S)
					add("cracker", x, 13, S)
					local at, z, dir = x, 15, S
					for _ = 1, rng(1, 8) do
						add(LANES[rng(1, #LANES)], at, z, dir)
						at += if dir == simkit.E then 1 elseif dir == simkit.W then -1 else 0
						z += if dir == S then 1 elseif dir == simkit.N then -1 else 0
						if rng(1, 3) == 1 then
							dir = (dir + (if rng(1, 2) == 1 then 1 else 3)) % 4
						end
					end
					add(if rng(1, 4) == 1 then "forge" else "portal", at, z, dir)
				end
				world:step(1)
				local ids = {}
				for id, building in world.plots[PLOT].byId do
					if building.typeId == "drill" or building.typeId == "cracker" then
						table.insert(ids, id)
						world:apply(PLOT, { kind = "SetTier", id = id, tier = 3 })
					end
				end
				world:apply(PLOT, { kind = "Boost", buildingIds = ids, permille = 3000, untilTick = 100_000 })
				world:step(2)
				for tick = 3, 250 do
					copy:restore(PLOT, world:snapshot(PLOT))
					copy:stepPlot(PLOT)
					local needs, waits = copy:hasGuessed(PLOT), world:needsNextLuck(PLOT)
					world:step(tick * 7_919)
					seen += if needs and waits then 1 else 0
					missed += if needs and not waits then 1 else 0
					needless += if waits and not world:hasRolled(PLOT) then 1 else 0
				end
			end
			-- Then a plot would stand still for luck that never comes.
			expect(needless).toBe(0)
			-- Where belts merge it can't tell, and the plot may be fetched again.
			expect(seen > 400).toBe(true)
			expect(missed < seen / 10).toBe(true)
		end
	)

	it("isn't waited for by a cracker that is gone, moved or emptied", function()
		local commands: { any } = {
			{ kind = "Remove", id = 0 },
			{ kind = "Move", id = 0, floor = 1, x = 4, z = 4, rot = S },
			{ kind = "ClearItems" },
		}
		for _, command in commands do
			local set = begin()
			local mirror = set.mirror
			local tick = 0
			repeat
				tick += 1
				set.tick()
				mirror:advance(tick)
			until set.client:firstOpen(PLOT)
			local change = table.clone(command)
			if change.id then
				change.id = set.client:buildingAt(PLOT, 1, 12, 18).id
			end
			set.client:apply(PLOT, change)
			set.client:stepPlot(PLOT, 1)
			expect(set.client:firstOpen(PLOT)).toBe(nil)
			expect(set.client:needsLuck(PLOT)).toBe(false)
			-- And its luck, when it comes, changes nothing.
			local before = set.client:hash(PLOT)
			set.client:settle(PLOT, set.client:tick(PLOT) - 1, 12_345)
			expect(set.client:hash(PLOT)).toBe(before)
		end
	end)

	it("is in a snapshot for the crafts under way", function()
		local set = begin()
		local server = set.server
		repeat
			set.tick()
		until server:view(PLOT, server:buildingAt(PLOT, 1, 12, 18).id) == "Working"
		local mirror = Mirror.new(set.client, PLOT, { ticked = function() end, loaded = function() end })
		mirror:hearSnapshot(50, server:snapshot(PLOT))
		expect(set.client:hash(PLOT)).toBe(server:hash(PLOT))
		for tick = 51, 90 do
			local sent = set.tick()
			if sent.luck then
				mirror:hearLuck(tick, sent.luck)
			end
			mirror:hearHash(tick, sent.hash)
			mirror:advance(tick)
		end
		expect(mirror.matches).toBe(40)
	end)
end)

-- Six plots with three crackers each, going as fast as they can ----------------------------------------------------------

local COLUMNS = { { 16, 1 }, { 10, 1 }, { 6, 3 } }

-- With `belts`, each sells over a belt that is slower than an overcharged cracker, which then has to wait for room.
local function build(session: place.Session, player: place.Player, belts: boolean?)
	local simService = session.server(SIM_SERVICE)
	local plotIndex = assert(session.plots.getPlot(player))
	simService.unlockFloor(plotIndex, 2)
	local layout: { any } = {}
	for _, at in COLUMNS do
		table.insert(layout, put("drill", at[1], at[2], S, { floor = 2, tier = 3 }))
		table.insert(layout, put("cracker", at[1], at[2] + 2, S, { floor = 2, tier = 3 }))
		if belts then
			table.insert(layout, put("belt", at[1], at[2] + 4, S, { floor = 2 }))
		end
		table.insert(layout, put("cash_portal", at[1], at[2] + (if belts then 5 else 4), S, { floor = 2 }))
	end
	expect(simService.place(plotIndex, layout)).toEqual({})
end

local function crowd(options: any, belts: boolean?): (place.Session, { place.Player })
	local session = place.start(options)
	local players = {}
	for index = 1, 6 do
		local player = session:join()
		-- In the middle of the shaft, near all six.
		player.camera = { X = 0, Y = 0, Z = 0 }
		players[index] = player
		session:run(0.2)
		build(session, player, belts)
	end
	session:run(12)
	return session, players
end

local function hang(session: place.Session, seconds: number)
	local heartbeat = session.heartbeat
	session.heartbeat = { Fire = function() end }
	session:run(seconds)
	session.heartbeat = heartbeat
	heartbeat:Fire(seconds)
end

local function resyncs(player: place.Player): number
	return player.client(SIM_CLIENT).stats().resyncs
end

-- Checks that all copies are right by the last hashes, and that those are new.
local function expectRight(session: place.Session, players: { place.Player })
	for _, player in players do
		local stats = player.client(SIM_CLIENT).stats()
		local count = 0
		for _, plot in stats.plots do
			count += 1
			expect(plot.mismatches).toBe(0)
			expect(plot.lastCheck.mine).toBe(plot.lastCheck.server)
			expect(stats.serverTick - plot.lastCheck.tick < 70).toBe(true)
		end
		expect(count).toBe(#session.players)
	end
end

describe("six plots full of crackers", function()
	it("stay in step without being fetched", function()
		local session, players = crowd({ latency = 0.08, jitter = 0.04, quiet = true })
		session:run(60)
		for _, player in players do
			expect(resyncs(player)).toBe(0)
			expect(player.client(SIM_CLIENT).stats().delay <= 4).toBe(true)
		end
		expectRight(session, players)
	end)

	it("aren't fetched for messages that are late now and then", function()
		local session, players = crowd({ latency = 0.08, jitter = 0.04, quiet = true })
		for _ = 1, 20 do
			session.options.latency = 0.6
			session:run(0.3)
			session.options.latency = 0.08
			session:run(3)
		end
		session:run(8)
		for _, player in players do
			expect(resyncs(player)).toBe(0)
		end
		expectRight(session, players)
	end)

	-- Overcharged, a cracker does more than a craft's work in a tick, so an idle one rolls and makes a gem on one tick. The
	-- luck of such a tick has to be there before the tick is run at all.
	local CASES = {
		{ late = 0.4, belts = false },
		{ late = 1, belts = false },
		{ late = 0.4, belts = true },
		{ late = 1, belts = true },
	}
	for _, case in CASES do
		local late, belts = case.late, case.belts
		local where = if belts then "sell over a slow belt" else "sell straight away"
		it(`aren't fetched when overcharged, for messages {late} s late now and then, and {where}`, function()
			local session, players = crowd({ latency = 0.08, jitter = 0.04, quiet = true }, belts)
			local sim = session.server(SIM_SERVICE)
			for plotIndex = 1, 6 do
				local ids = {}
				for id, building in sim.world().plots[plotIndex].byId do
					if building.typeId == "drill" or building.typeId == "cracker" then
						table.insert(ids, id)
					end
				end
				local untilTick = sim.world():tick(plotIndex) + 900
				local boost = { kind = "Boost", buildingIds = ids, permille = 3000, untilTick = untilTick }
				expect(sim.issue(plotIndex, boost)).toBe(true)
			end
			session:run(5)

			-- The longest that any of the first player's copies stands still.
			local client = players[1].client(SIM_CLIENT)
			local last: { [number]: number }, still: { [number]: number } = {}, {}
			local function longest(seconds: number): number
				local most = 0
				session:run(seconds, function()
					for plotIndex, plot in client.stats().plots do
						still[plotIndex] = if plot.tick == last[plotIndex] then still[plotIndex] + 1 / 60 else 0
						last[plotIndex] = plot.tick
						most = math.max(most, still[plotIndex])
					end
				end)
				return most
			end
			-- A tick takes 0.1 s.
			expect(longest(6) < 0.15).toBe(true)
			local most = 0
			for _ = 1, 9 do
				session.options.latency = late
				most = math.max(most, longest(0.3))
				session.options.latency = 0.08
				most = math.max(most, longest(5.7))
			end
			expect(most < late).toBe(true)
			for _, player in players do
				expect(resyncs(player)).toBe(0)
			end
			session:run(8)
			expectRight(session, players)
		end)
	end

	it("go on after the server stops, players come late and leave, look away and back, and Recore", function()
		local session, players = crowd({ latency = 0.08, jitter = 0.04, quiet = true })
		for _, seconds in { 0.7, 1.3, 4 } do
			hang(session, seconds)
			session:run(12)
			expectRight(session, players)
		end
		for _, player in players do
			-- One each for the two stops that are long enough to skip ticks.
			expect(resyncs(player) <= 18).toBe(true)
		end

		session:leave(table.remove(players, 6) :: any)
		session:run(1)
		local late = session:join()
		late.camera = { X = 0, Y = 0, Z = 0 }
		table.insert(players, late)
		session:run(0.2)
		build(session, late)
		players[1].camera = { X = 0, Y = 5_000, Z = 0 }
		session.server(SIM_SERVICE).resetPlot(2)
		session:run(0.3)
		build(session, players[2])
		session:run(14)
		-- Out of range of all but its own.
		local seen = 0
		for _ in players[1].client(SIM_CLIENT).stats().plots do
			seen += 1
		end
		expect(seen).toBe(1)
		players[1].camera = { X = 0, Y = 0, Z = 0 }
		session:run(14)
		expectRight(session, players)
		expect(resyncs(late)).toBe(0)
	end)
end)
