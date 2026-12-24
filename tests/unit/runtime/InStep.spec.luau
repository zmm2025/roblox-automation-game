--!strict
-- What can put a client's copy of a factory out of step with the server's, and whether it finds its way back.

local WorldConfig = require("../../../src/shared/WorldConfig")
local harness = require("../../harness")
local place = require("../../place")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local E, S = simkit.E, simkit.S
local put, run, join = simkit.put, simkit.run, simkit.join

local SIM_SERVICE = "src/server/sim/SimService"
local SIM_CLIENT = "src/client/sim/SimClient"
local BUILD_CLIENT = "src/client/sim/BuildClient"

-- A drill, three belts and the Core.
local LINE = join({ put("drill", 11, 17, S) }, run(12, 19, S, 3))
local LAG = { latency = 0.08, jitter = 0.04, quiet = true }

-- Puts a player's camera over the middle of a plot.
local function look(player: place.Player, plotIndex: number, up: number?)
	local x, y, z = WorldConfig.cellToWorldXYZ(plotIndex, 1, 12, 12)
	player.camera = { X = x, Y = y + (up or 10), Z = z }
end

-- Far enough up to be out of range of every plot.
local AWAY = 900

local function newPlayer(session: place.Session): (place.Player, any, any)
	local player = session:join()
	look(player, session.plots.getPlot(player))
	return player, player.client(SIM_CLIENT), player.client(BUILD_CLIENT)
end

-- Stops the server for some seconds while the clients go on.
local function hang(session: place.Session, seconds: number)
	local heartbeat = session.heartbeat
	session.heartbeat = { Fire = function() end }
	session:run(seconds)
	session.heartbeat = heartbeat
	heartbeat:Fire(seconds)
end

describe("after the server stops for a while", function()
	for _, seconds in { 10, 30 } do
		it(`for {seconds} s, factories go on at once`, function()
			local session = place.start(LAG)
			local _, simClient, buildClient = newPlayer(session)
			session:run(1)
			buildClient.placeBatch(LINE)
			session:run(10)
			hang(session, seconds)
			local before = simClient.stats().resyncs
			local last, stopped, longest = -1, 0, 0
			local slowest = 0
			for i = 1, 20 do
				local askedAt = session.now
				buildClient.place(put("belt", i, 1, E)):onApplied(function()
					slowest = math.max(slowest, session.now - askedAt)
				end)
				session:run(1, function()
					local tick = simClient.stats().plots[1].tick
					stopped = if tick == last then stopped + 1 / 60 else 0
					longest = math.max(longest, stopped)
					last = tick
				end)
			end
			local stats = simClient.stats()
			-- It has run ahead of the server, so it needs the plot once more, and no more than that.
			expect(stats.resyncs - before).toBe(1)
			expect(longest < 0.5).toBe(true)
			expect(slowest < 1).toBe(true)
			expect(stats.plots[1].lastCheck.mine).toBe(stats.plots[1].lastCheck.server)
		end)
	end

	for _, seconds in { 1.2, 1.6, 2, 2.4, 3, 5 } do
		it(`for only {seconds} s, factories go on at once too`, function()
			local session = place.start({ latency = 0.05, jitter = 0.02, quiet = true })
			local _, simClient, buildClient = newPlayer(session)
			session:run(1)
			buildClient.placeBatch(LINE)
			session:run(10)
			local before = simClient.stats().resyncs
			local last, stopped, longest = -1, 0, 0
			local function watch()
				local tick = simClient.stats().plots[1].tick
				stopped = if tick == last then stopped + 1 / 60 else 0
				longest = math.max(longest, stopped)
				last = tick
			end
			hang(session, seconds)
			for i = 1, 15 do
				buildClient.place(put("belt", i, 1, E))
				session:run(1, watch)
			end
			local stats = simClient.stats()
			expect(longest).toBeCloseTo(0, 0.4)
			expect(stats.resyncs - before).toBe(1)
			expect(stats.plots[1].mismatches).toBe(0)
			expect(stats.plots[1].lastCheck.mine).toBe(stats.plots[1].lastCheck.server)
		end)
	end

	it("clients hear of a short stop straight away", function()
		local session = place.start(LAG)
		local _, simClient = newPlayer(session)
		session:run(10.3)
		hang(session, 1.2)
		session:run(0.2)
		local ahead = simClient.stats().serverTick - session.server(SIM_SERVICE).tick()
		expect(math.abs(ahead) < 1.5).toBe(true)
	end)

	for seed = 1, 3 do
		it(`a player near all six plots fetches each once, and their delay stays short, seed {seed}`, function()
			local session = place.start({ latency = 0.08, jitter = 0.04, quiet = true, seed = seed })
			local player, simClient, buildClient = newPlayer(session)
			local builders = { buildClient }
			-- In the middle of the shaft, near all six.
			player.camera = { X = 0, Y = 0, Z = 0 }
			for _ = 2, 6 do
				local _, _, builder = newPlayer(session)
				table.insert(builders, builder)
			end
			session:run(15 + seed / 7)
			local mirrored = 0
			for _ in simClient.stats().plots do
				mirrored += 1
			end
			expect(mirrored).toBe(6)
			local delay = simClient.stats().delay
			hang(session, 4)
			for i = 1, 15 do
				for _, builder in builders do
					builder.place(put("belt", i, 1, E))
				end
				session:run(1)
			end
			-- A slow message or two may add a tick, but not the most.
			expect(simClient.stats().delay <= delay + 1).toBe(true)
			expect(simClient.stats().resyncs).toBe(6)
		end)
	end
end)

describe("a slow connection", function()
	-- Builds one belt every 1.5 s for a minute, and returns how often the client fetched its plot in that time.
	local function build(session: place.Session, simClient: any, buildClient: any, row: number): number
		local before = simClient.stats().resyncs
		for i = 1, 40 do
			buildClient.place(put("belt", 1 + i % 20, row + i // 20, E))
			session:run(1.5)
		end
		return simClient.stats().resyncs - before
	end

	for _, seconds in { 1, 1.5 } do
		it(`of {seconds} s each way stops fetching the plot again and again`, function()
			local session = place.start({ latency = seconds, jitter = 0.04, quiet = true })
			local _, simClient, buildClient = newPlayer(session)
			session:run(5)
			-- While it finds the delay it needs.
			build(session, simClient, buildClient, 1)
			expect(build(session, simClient, buildClient, 5)).toBe(0)
			session:run(10)
			local stats = simClient.stats()
			expect(stats.delay > 8 and stats.delay <= 20).toBe(true)
			expect(stats.plots[1].lastCheck.mine).toBe(stats.plots[1].lastCheck.server)
			expect(stats.serverTick - stats.plots[1].lastCheck.tick < 100).toBe(true)
			expect(#simClient.layout(1)).toBe(#session.server(SIM_SERVICE).layout(1))
			-- And it comes back once the connection is quick.
			session.options.latency = 0.08
			session:run(200)
			expect(simClient.stats().delay).toBe(3)
		end)
	end

	for _, spell in { { 1, 20 }, { 1.5, 20 }, { 2.5, 20 }, { 3, 10 } } do
		it(`of {spell[1]} s each way for {spell[2]} s is soon forgotten`, function()
			local session = place.start({ latency = 0.08, jitter = 0.04, quiet = true })
			local player, simClient, buildClient = newPlayer(session)
			for _ = 2, 6 do
				newPlayer(session)
			end
			session:run(10)
			local wasNear = simClient.stats().plots
			session.options.latency = spell[1]
			for i = 1, spell[2] do
				buildClient.place(put("belt", i, 1, E))
				session:run(1)
			end
			session.options.latency = 0.08
			-- For the last slow messages to come.
			session:run(4)
			expect(simClient.stats().delay > 8).toBe(true)
			-- A plot that comes into range now is ahead of where the client plays, which is no reason to fetch it twice.
			player.camera = { X = 0, Y = 0, Z = 0 }
			session:run(18)
			local came = 0
			for plotIndex, plot in simClient.stats().plots do
				if wasNear[plotIndex] == nil then
					came += 1
					expect(plot.resyncs).toBe(0)
				end
			end
			expect(came > 0).toBe(true)
			expect(simClient.stats().delay <= 8).toBe(true)
		end)
	end

	-- The least a message takes, and how much longer it may take.
	for _, line in { { 0.08, 0.04 }, { 0.3, 0.04 }, { 0.71, 0.04 }, { 0.75, 0 } } do
		local latency, jitter = line[1], line[2]
		it(`isn't one of {latency} s each way and up to {jitter} s more, when the server stops`, function()
			-- The delay on every frame, with `slowest` as the furthest it may go, and which of them was the first after
			-- the stop.
			local function delays(seconds: number, slowest: number): ({ number }, number)
				local session = place.start({ latency = latency, jitter = jitter, quiet = true })
				local player, simClient, buildClient = newPlayer(session)
				player.client("src/shared/net/SyncConfig").DELAY.slowest = slowest
				local list = {}
				local function note()
					table.insert(list, simClient.stats().delay)
				end
				session:run(20, note)
				local first = #list + 1
				hang(session, seconds)
				for i = 1, 60 do
					buildClient.place(put("belt", 1 + i % 20, 1 + i // 20, E))
					session:run(1, note)
				end
				return list, first
			end
			for _, seconds in { 1, 2, 4, 10, 30 } do
				local list, first = delays(seconds, 20)
				local most = 0
				for _, delay in list do
					most = math.max(most, delay)
				end
				expect(most <= 8).toBe(true)
				expect(list[#list] <= list[first - 1]).toBe(true)
				-- The same on every frame as when nobody could go further.
				expect(list).toEqual((delays(seconds, 8)))
			end
		end)
	end
end)

describe("a plot seen from far away", function()
	it("gets its new floors as they open, before anything is built", function()
		local session = place.start(LAG)
		newPlayer(session)
		local b, simB = newPlayer(session)
		look(b, 2, AWAY)
		session:run(1)
		local changed: { number } = {}
		simB.layoutChanged:Connect(function(plotIndex: number)
			table.insert(changed, simB.plotInfo(plotIndex).unlockedFloors)
		end)
		session.server(SIM_SERVICE).unlockFloor(1, 3)
		session:run(5)
		expect(simB.isSubscribed(1)).toBe(false)
		expect(changed).toEqual({ 2, 3 })
	end)

	it("still shows what is built when it changed hands as it was asked for", function()
		local session = place.start({ latency = 0.1 })
		local a = newPlayer(session)
		local b, simB = newPlayer(session)
		look(b, 2, AWAY)
		session:run(2)
		-- B comes near for a moment, just as A leaves and C gets the plot.
		look(b, 1)
		local frames = 0
		while simB.stats().plots[1] == nil do
			session:run(1 / 60)
			frames += 1
			assert(frames < 100, "B never asked for the plot")
		end
		session:leave(a)
		local _, _, buildC = newPlayer(session)
		look(b, 2, AWAY)
		session:run(1)
		buildC.placeBatch(LINE)
		session:run(5)
		expect(simB.plotInfo(1).ownerUserId).toBe(3)
		expect(simB.isSubscribed(1)).toBe(false)
		expect(#simB.layout(1)).toBe(#LINE)
		expect(session.server(SIM_SERVICE).stats().hashes[1].subscribers).toBe(1)
	end)
end)

describe("a snapshot", function()
	it("is made once for everyone who asks before the next tick", function()
		local session = place.start({ quiet = true })
		local players = {}
		for _ = 1, 4 do
			local player = newPlayer(session)
			look(player, 1)
			table.insert(players, player)
		end
		session:run(3)
		local world = session.server(SIM_SERVICE).world()
		local made = 0
		local snapshot = world.snapshot
		world.snapshot = function(...)
			made += 1
			return snapshot(...)
		end
		for _, player in players do
			player.client("build/net/Client").RequestResync.fire({ plot = 1 })
		end
		session:run(1 / 60)
		session:run(1 / 60)
		world.snapshot = nil
		expect(made).toBe(1)
	end)

	it("is the emptied plot when a Recore comes between two that ask on one tick", function()
		local session = place.start({ quiet = true })
		local player, simClient, buildClient = newPlayer(session)
		session:run(1)
		buildClient.placeBatch(LINE)
		session:run(3)
		local fire = player.client("build/net/Client").RequestResync.fire
		fire({ plot = 1 })
		session:run(1 / 60)
		session.server(SIM_SERVICE).resetPlot(1)
		fire({ plot = 1 })
		session:run(12)
		expect(simClient.layout(1)).toEqual({})
		expect(simClient.stats().plots[1].mismatches).toBe(0)
	end)
end)

describe("a snapshot and a hash of one tick", function()
	-- A copy at tick 0 of an empty plot, about to switch to a snapshot of tick 1 that has a line on it. The hash is
	-- the one that comes with it.
	local function switch(change: number): any
		local content = place.load("src/shared/content/Content")
		local Sim = place.load("src/shared/sim/Sim")
		local Mirror = place.load("src/client/sim/Mirror")
		local server, client = Sim.new(content), Sim.new(content)
		server:addPlot(1, 5)
		client:addPlot(1, 5)
		local mirror = Mirror.new(client, 1, { ticked = function() end, loaded = function() end })
		mirror:hearSnapshot(0, server:snapshot(1))
		for _, building in LINE do
			local command = table.clone(building) :: any
			command.kind = "Place"
			server:apply(1, command)
		end
		server:stepPlot(1)
		expect(#server:layout(1)).toBe(#LINE)
		mirror:hearHash(1, server:hash(1) + change)
		mirror:hearSnapshot(1, server:snapshot(1))
		mirror:advance(1)
		return mirror
	end

	it("are held against each other, not against the copy that goes", function()
		local mirror = switch(0)
		expect(mirror.matches).toBe(1)
		expect(mirror.mismatches).toBe(0)
		expect(mirror.outOfStep).toBe(false)
	end)

	it("show at once when the snapshot itself is wrong", function()
		local mirror = switch(1)
		expect(mirror.mismatches).toBe(1)
		expect(mirror.outOfStep).toBe(true)
	end)
end)

describe("a change that the server has agreed to", function()
	-- A player with a line, and what counts as shown. Every request that is shown is checked against their copy.
	local function start(): (any, any, any, any)
		local session = place.start({ latency = 0.1, quiet = true })
		local player, simClient, buildClient = newPlayer(session)
		session:run(1)
		buildClient.placeBatch(LINE)
		session:run(3)
		return session, player, simClient, buildClient
	end

	-- Loses the reliable messages to a player from now on, or no longer.
	local function lose(session: any, player: any, isLosing: boolean)
		local ends = session.toClient[player]
		ends.kept = ends.kept or ends.reliable
		ends.reliable = if isLosing then { Fire = function() end } else ends.kept
	end

	local function isThere(simClient: any, x: number, z: number): boolean
		return simClient.world():buildingAt(1, 1, x, z) ~= nil
	end

	it("isn't shown when its commands were lost, until the plot is fetched again", function()
		local session, player, simClient, buildClient = start()
		local request = buildClient.place(put("belt", 2, 2, E))
		request:onAnswer(function()
			lose(session, player, true)
		end)
		local thereAt: boolean? = nil
		request:onApplied(function()
			thereAt = isThere(simClient, 2, 2)
		end)
		session:run(0.8)
		lose(session, player, false)
		expect(request.status).toBe("Accepted")
		expect(isThere(simClient, 2, 2)).toBe(false)
		-- The next hash tells.
		session:run(8)
		expect(request.status).toBe("Applied")
		expect(thereAt).toBe(true)
	end)

	it("counts as shown at the next hash when its lost commands changed nothing", function()
		local session, player, simClient, buildClient = start()
		local forge = put("forge", 6, 6, E)
		buildClient.place(forge)
		session:run(2)
		local resyncs = simClient.stats().resyncs
		local request =
			buildClient.batch({ { kind = "Pause", id = simClient.world():buildingAt(1, 1, 6, 6).id, paused = false } })
		request:onAnswer(function()
			lose(session, player, true)
		end)
		session:run(0.8)
		lose(session, player, false)
		expect(request.status).toBe("Accepted")
		session:run(8)
		expect(request.status).toBe("Applied")
		expect(simClient.stats().resyncs).toBe(resyncs)
	end)

	it("is shown once it is there, with a resync at any moment around it", function()
		local session, _, simClient, buildClient = start()
		for i = 0, 11 do
			local wasThere: boolean? = nil
			local request
			local function build()
				request = buildClient.place(put("belt", 1 + i, 1, E))
				request:onApplied(function()
					wasThere = isThere(simClient, 1 + i, 1)
				end)
			end
			if i < 6 then
				simClient.resync(1)
				session:run(i / 15)
				build()
			else
				build()
				session:run((i - 5) / 10)
				simClient.resync(1)
			end
			session:run(4)
			expect(request.status).toBe("Applied")
			expect(wasThere).toBe(true)
		end
	end)

	it("doesn't wait for good when a Recore comes before its tick", function()
		local session, _, simClient, buildClient = start()
		local request = buildClient.place(put("belt", 2, 2, E))
		local isReset = false
		-- On the frame that the server says yes, before the tick.
		local simService = session.server(SIM_SERVICE)
		session:run(4, function()
			if not isReset and #simService.layout(1) == #LINE + 1 then
				isReset = true
				simService.resetPlot(1)
			end
		end)
		expect(isReset).toBe(true)
		expect(isThere(simClient, 2, 2)).toBe(false)
		expect(request.status).toBe("Applied")
	end)
end)

describe("what a copy remembers of the ticks it ran", function()
	local function newMirror(): (any, any)
		local content = place.load("src/shared/content/Content")
		local Sim = place.load("src/shared/sim/Sim")
		local server, client = Sim.new(content), Sim.new(content)
		server:addPlot(1, 5)
		client:addPlot(1, 5)
		local mirror = place.load("src/client/sim/Mirror").new(client, 1, {
			ticked = function() end,
			loaded = function() end,
		})
		mirror:hearSnapshot(0, server:snapshot(1))
		return mirror, server
	end
	local NOTHING = { { kind = "SetSpeed", permille = 1000 } }

	local function count(mirror: any): number
		local n = 0
		for _ in mirror.ran do
			n += 1
		end
		return n
	end

	it("is which had their commands, and not that it passed the others", function()
		local mirror = newMirror()
		mirror:hearCommands(2, NOTHING)
		for tick = 1, 3 do
			mirror:advance(tick)
		end
		expect(mirror:hasRun(1)).toBe(false)
		expect(mirror:hasRun(2)).toBe(true)
		expect(mirror:hasRun(3)).toBe(false)
		expect(mirror:hasRun(4)).toBe(false)
	end)

	it("stays small over a long session, with hashes and without", function()
		local mirror, server = newMirror()
		local most = 0
		for tick = 1, 3000 do
			server:apply(1, NOTHING[1])
			server:stepPlot(1)
			mirror:hearCommands(tick, NOTHING)
			-- They stop coming half way.
			if tick % 50 == 0 and tick <= 1500 then
				mirror:hearHash(tick, server:hash(1))
				expect(mirror:hasRun(tick - 7)).toBe(true)
			end
			mirror:advance(tick)
			expect(mirror:hasRun(tick)).toBe(true)
			if tick % 50 == 0 and tick <= 1500 then
				expect(count(mirror)).toBe(0)
			end
			most = math.max(most, count(mirror))
		end
		expect(most <= 100).toBe(true)
	end)

	it("goes when a snapshot takes it back to before them", function()
		local mirror, server = newMirror()
		server:stepPlot(1)
		local early = server:snapshot(1)
		mirror:hearCommands(3, NOTHING)
		for tick = 1, 4 do
			mirror:advance(tick)
		end
		expect(mirror:hasRun(3)).toBe(true)
		mirror:hearSnapshot(1, early)
		expect(mirror:hasRun(1)).toBe(true)
		expect(mirror:hasRun(3)).toBe(false)
	end)
end)

-- Everything that happens to a plot, at random: joining with a factory, leaving, Recores, floors, boosts, builds, looking
-- in from near and far, and the server stopping.
describe("a busy server", function()
	local TYPES = {
		"belt",
		"belt",
		"belt",
		"splitter",
		"sorter",
		"bridge",
		"lift",
		"forge",
		"cracker",
		"crafter",
		"cash_portal",
		"drill",
	}

	for seed = 1, 6 do
		it(`ends with every copy right, seed {seed}`, function()
			local rng = simkit.rng(seed * 7919)
			local session = place.start({
				latency = 0.03 + rng(0, 15) / 100,
				jitter = rng(0, 12) / 100,
				quiet = true,
				seed = seed,
			})
			local simService = session.server(SIM_SERVICE)
			local floors = simService.world().catalog.content.floors
			local clients: { { player: place.Player, sim: any, build: any } } = {}

			local function anything(): any
				local typeId, floor = TYPES[rng(1, #TYPES)], rng(1, 3)
				local x, z = rng(0, 23), rng(0, 23)
				if typeId == "drill" then
					local nodes = floors[floor].nodes
					local node = nodes[rng(1, #nodes)]
					x, z = node.x, node.z
				end
				return put(typeId, x, z, rng(0, 3), { floor = floor, tier = rng(1, 3) })
			end

			-- What each client asked for.
			local asked: { { by: any, request: any } } = {}
			local function ask(client: any, request: any)
				table.insert(asked, { by = client, request = request })
			end

			local function enter()
				local player, sim, build = newPlayer(session)
				table.insert(clients, { player = player, sim = sim, build = build })
				if rng(1, 2) == 1 then
					-- Somebody with a save.
					local plotIndex = session.plots.getPlot(player)
					simService.unlockFloor(plotIndex, rng(1, 4))
					local layout: { any } = {}
					for _ = 1, rng(5, 60) do
						table.insert(layout, anything())
					end
					simService.place(plotIndex, layout)
				end
			end

			for _ = 1, 5 do
				enter()
			end
			for _ = 1, 300 do
				local at = rng(1, #clients)
				local client = clients[at]
				local plotIndex = session.plots.getPlot(client.player)
				local ids: { number } = {}
				simService.world():forEachBuilding(plotIndex, function(building)
					table.insert(ids, building.id)
				end)
				table.sort(ids)
				local id = if #ids > 0 then ids[rng(1, #ids)] else 1
				local choice = rng(1, 100)
				if choice <= 3 and #clients > 1 then
					session:leave(client.player)
					table.remove(clients, at)
				elseif choice <= 7 and #clients < 6 then
					enter()
				elseif choice <= 9 then
					simService.resetPlot(plotIndex)
					simService.issue(plotIndex, { kind = "SetSpeed", permille = 1500 })
				elseif choice <= 12 then
					simService.unlockFloor(plotIndex, rng(2, 6))
				elseif choice <= 25 then
					look(client.player, rng(1, 6), if rng(1, 3) == 1 then AWAY else 10)
				elseif choice == 26 then
					hang(session, rng(1, 40) / 10)
				elseif choice <= 30 then
					local untilTick = simService.world():tick(plotIndex) + 60
					simService.issue(
						plotIndex,
						{ kind = "Boost", buildingIds = ids, permille = 3000, untilTick = untilTick }
					)
					simService.issue(plotIndex, { kind = "SetNextVariant", drillId = id, variant = "golden" })
				elseif choice <= 60 then
					ask(client, client.build.placeBatch(run(rng(0, 20), rng(0, 20), rng(0, 3), rng(2, 8), rng(1, 3))))
				elseif choice <= 80 then
					ask(client, client.build.place(anything()))
				elseif choice <= 84 then
					ask(client, client.build.remove(id))
				elseif choice <= 88 then
					ask(client, client.build.move(id, rng(1, 3), rng(0, 23), rng(0, 23), rng(0, 3)))
				elseif choice <= 92 then
					ask(client, client.build.batch({ { kind = "Pause", id = id, paused = rng(1, 2) == 1 } }))
				elseif choice <= 96 then
					ask(client, client.build.clearBelt(id, rng(1, 2) == 1))
				else
					ask(client, client.build.setTier(id, rng(2, 3)))
				end
				session:run(rng(0, 40) / 100)
			end

			-- Long enough for the last resyncs, and for plots that were looked away from to be let go.
			session:run(25)
			local before = {}
			for i, client in clients do
				before[i] = client.sim.stats().resyncs
			end
			session:run(12)
			local wrong = {}
			local mirrored: { [number]: number } = {}
			for i, client in clients do
				local stats = client.sim.stats()
				local name = `player {client.player.UserId}`
				if stats.resyncs ~= before[i] then
					table.insert(wrong, `{name} is still resyncing`)
				end
				for plotIndex = 1, 6 do
					local info, owner = client.sim.plotInfo(plotIndex), session.plots.getOwner(plotIndex)
					if (info and info.ownerUserId) ~= (owner and owner.UserId) then
						table.insert(wrong, `{name} has the wrong owner for plot {plotIndex}`)
					elseif owner then
						local plot = stats.plots[plotIndex]
						if plot then
							mirrored[plotIndex] = (mirrored[plotIndex] or 0) + 1
							local last = plot.lastCheck
							if plot.mismatches > 0 or last.mine ~= last.server or stats.serverTick - last.tick > 60 then
								table.insert(wrong, `{name}'s copy of plot {plotIndex} is out of step`)
							end
						end
						if info.unlockedFloors ~= session.plots.getUnlocked(plotIndex) then
							table.insert(wrong, `{name} has the wrong floors for plot {plotIndex}`)
						end
						if #client.sim.layout(plotIndex) ~= #simService.layout(plotIndex) then
							table.insert(wrong, `{name} has the wrong buildings for plot {plotIndex}`)
						end
					end
				end
			end
			for _, one in asked do
				local status = one.request.status
				if table.find(clients, one.by) and status ~= "Applied" and status ~= "Refused" then
					table.insert(wrong, `player {one.by.player.UserId} still waits for a request that is {status}`)
				end
			end
			for plotIndex, known in simService.stats().hashes do
				if known.subscribers ~= (mirrored[plotIndex] or 0) then
					table.insert(wrong, `plot {plotIndex} is sent to players who don't want it`)
				end
			end
			expect(wrong).toEqual({})
		end)
	end
end)
