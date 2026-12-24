--!strict
-- The server and its clients together.

local SyncConfig = require("../../../src/shared/net/SyncConfig")
local WorldConfig = require("../../../src/shared/WorldConfig")
local harness = require("../../harness")
local place = require("../../place")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local N, E, S = simkit.N, simkit.E, simkit.S
local put, run, join = simkit.put, simkit.run, simkit.join

local SIM_SERVICE = "src/server/sim/SimService"
local SIM_CLIENT = "src/client/sim/SimClient"
local BUILD_CLIENT = "src/client/sim/BuildClient"

-- A drill, three belts and the Core.
local LINE = join({ put("drill", 11, 17, S) }, run(12, 19, S, 3))
local LAG = { latency = 0.08, jitter = 0.04 }

-- Puts a player's camera over the middle of a plot, on floor 1.
local function look(player: place.Player, plotIndex: number, up: number?)
	local x, y, z = WorldConfig.cellToWorldXYZ(plotIndex, 1, 12, 12)
	player.camera = { X = x, Y = y + (up or 10), Z = z }
end

local function newPlayer(session: place.Session): (place.Player, any, any)
	local player = session:join()
	look(player, session.plots.getPlot(player))
	return player, player.client(SIM_CLIENT), player.client(BUILD_CLIENT)
end

-- Counts how often a signal fires, and keeps its last arguments.
local function watch(signal: any): { count: number, last: { any } }
	local seen = { count = 0, last = {} :: { any } }
	signal:Connect(function(...)
		seen.count += 1
		seen.last = { ... }
	end)
	return seen
end

-- Checks that a client's copy of a plot has matched the server's every time.
local function expectInStep(simClient: any, plotIndex: number, least: number)
	local plot = simClient.stats().plots[plotIndex]
	expect(plot.mismatches).toBe(0)
	expect(plot.resyncs).toBe(0)
	expect(plot.matches >= least).toBe(true)
end

describe("a player's own plot", function()
	it("is mirrored as soon as they join", function()
		local session = place.start(LAG)
		local _, simClient = newPlayer(session)
		local added, loaded = watch(simClient.plotAdded), watch(simClient.snapshotLoaded)
		expect(simClient.localPlot()).toBe(nil)
		session:run(1)
		expect(added.last).toEqual({ 1 })
		expect(loaded.last).toEqual({ 1 })
		expect(simClient.localPlot()).toBe(1)
		expect(simClient.isSubscribed(1)).toBe(true)
		expect(simClient.plotInfo(1).unlockedFloors).toBe(1)
	end)

	it("stays the same as the server's for a minute", function()
		local session = place.start(LAG)
		local _, simClient, buildClient = newPlayer(session)
		local simService = session.server(SIM_SERVICE)
		local sold = 0
		simService.statsDrained:Connect(function(plotIndex, stats)
			expect(plotIndex).toBe(1)
			sold += simkit.total(stats.soldCount, "sunstone_ore")
		end)
		session:run(1)
		buildClient.placeBatch(LINE)
		session:run(60)
		expectInStep(simClient, 1, 11)
		-- One every two seconds, after the few it takes to get there.
		expect(sold >= 27 and sold <= 30).toBe(true)
	end)

	it("plays smoothly", function()
		local session = place.start(LAG)
		local player, simClient, buildClient = newPlayer(session)
		session:run(1)
		buildClient.placeBatch(LINE)
		session:run(30)
		local before = simClient.stats().tick
		local least, most = math.huge, 0
		local alphas: { [number]: boolean } = {}
		session:run(10, function()
			local now = simClient.stats().tick
			least = math.min(least, now - before)
			most = math.max(most, now - before)
			before = now
			alphas[simClient.renderAlpha() * 10 // 1] = true
			-- It shows what is happening between the last tick and the next.
			expect(now - simClient.stats().plots[1].tick < 1.0001).toBe(true)
		end)
		expect(least > 0.12).toBe(true)
		expect(most < 0.22).toBe(true)
		local different = 0
		for _ in alphas do
			different += 1
		end
		expect(different >= 5).toBe(true)
		expect(player.client(SIM_CLIENT).renderAlpha(6)).toBe(0)
	end)

	it("says what happens on each tick", function()
		local session = place.start(LAG)
		local _, simClient, buildClient = newPlayer(session)
		local placed, sold = 0, 0
		simClient.ticked:Connect(function(plotIndex, events)
			expect(plotIndex).toBe(1)
			for _, event in events do
				placed += if event.kind == "Placed" then 1 else 0
				sold += if event.kind == "Sold" then 1 else 0
			end
		end)
		session:run(1)
		buildClient.placeBatch(LINE)
		session:run(20)
		expect(placed).toBe(4)
		expect(sold > 5).toBe(true)
	end)

	it("doesn't send anything when nothing changes", function()
		local session = place.start(LAG)
		local _, _, buildClient = newPlayer(session)
		session:run(1)
		buildClient.placeBatch(LINE)
		session:run(5)
		session.sent = { messages = 0, bytes = 0, largest = 0 }
		session:run(60)
		-- A clock every second and a hash every five.
		expect(session.sent.messages <= 61 + 13).toBe(true)
		expect(session.sent.bytes <= 61 * 13 + 13 * 10).toBe(true)
	end)
end)

describe("a build request", function()
	it("is answered, and then shows up", function()
		local session = place.start(LAG)
		local _, simClient, buildClient = newPlayer(session)
		session:run(1)
		local answered, applied = watch(buildClient.answered), watch(buildClient.applied)
		local there = nil
		local request = buildClient.place(put("belt", 4, 4, E))
		request:onApplied(function()
			there = simClient.world():buildingAt(1, 1, 4, 4) ~= nil
		end)
		expect(request.status).toBe("Sent")
		local answer: { any } = {}
		request:onAnswer(function(ok, reason)
			answer = { ok, reason }
		end)
		session:run(0.35)
		expect(request.status).toBe("Accepted")
		expect(answer[1]).toBe(true)
		expect(answer[2]).toBe("Ok")
		expect(answered.count).toBe(1)
		expect(applied.count).toBe(0)
		session:run(0.6)
		expect(request.status).toBe("Applied")
		expect(applied.last[1]).toBe(request)
		expect(there).toBe(true)
		-- Asking late still gets an answer.
		local late = 0
		request:onAnswer(function()
			late += 1
		end)
		request:onApplied(function()
			late += 1
		end)
		expect(late).toBe(2)
	end)

	it("can be each kind", function()
		local session = place.start(LAG)
		local _, simClient, buildClient = newPlayer(session)
		session:run(1)
		buildClient.placeBatch({ put("belt", 4, 4, E), put("forge", 8, 8, N), put("sorter", 2, 2, N) })
		session:run(1)
		local world = simClient.world()
		local function idAt(x: number, z: number): number
			return world:buildingAt(1, 1, x, z).id
		end
		local belt, forge, sorter = idAt(4, 4), idAt(8, 8), idAt(2, 2)
		buildClient.move(belt, 1, 5, 5, S)
		buildClient.setTier(forge, 2)
		buildClient.configure(sorter, nil, "any_variant")
		local swap: { any } = {
			{ kind = "Remove", id = sorter },
			{ kind = "Place", typeId = "belt", floor = 1, x = 2, z = 2, rot = N },
		}
		buildClient.batch(swap)
		session:run(2)
		expect(idAt(5, 5)).toBe(belt)
		expect(world:building(1, belt).rot).toBe(S)
		expect(world:building(1, forge).tier).toBe(2)
		expect(world:buildingAt(1, 1, 2, 2).typeId).toBe("belt")
		buildClient.remove(forge)
		session:run(6)
		expect(world:building(1, forge)).toBe(nil)
		expectInStep(simClient, 1, 1)
	end)

	it("is refused for a reason, and changes nothing", function()
		local session = place.start(LAG)
		newPlayer(session)
		local _, _, buildClient = newPlayer(session)
		local simService = session.server(SIM_SERVICE)
		session:run(1)
		buildClient.place(put("belt", 4, 4, E))
		session:run(1)
		local before = { simService.layout(1), simService.layout(2) }

		local function reasonFor(commands: { any }, plotIndex: number?): string
			local request = buildClient.batch(commands, plotIndex)
			session:run(1)
			expect(request.status).toBe("Refused")
			return request.reason
		end
		local function belt(x: number, z: number, floor: number?): any
			return { kind = "Place", typeId = "belt", floor = floor or 1, x = x, z = z, rot = N }
		end
		expect(reasonFor({ belt(4, 4) })).toBe("Occupied")
		expect(reasonFor({ belt(3, 4), belt(4, 4) })).toBe("Occupied")
		expect(reasonFor({ belt(6, 6), belt(6, 6) })).toBe("Occupied")
		expect(reasonFor({ belt(6, 6, 2) })).toBe("FloorLocked")
		expect(reasonFor({ belt(30, 6) })).toBe("OutOfBounds")
		expect(reasonFor({ belt(6, 6) }, 1)).toBe("NotYourPlot")
		expect(reasonFor({ belt(6, 6) }, 3)).toBe("NotYourPlot")
		expect(reasonFor({ belt(6, 6) }, 200)).toBe("NotYourPlot")
		expect(reasonFor({ { kind = "Remove", id = 99 } })).toBe("UnknownBuilding")
		expect(reasonFor({ belt(-1, 6) })).toBe("BadRequest")
		expect(reasonFor({})).toBe("BadRequest")

		expect({ simService.layout(1), simService.layout(2) }).toEqual(before)
		expect(simService.refusals()).toEqual({
			Occupied = 3,
			FloorLocked = 1,
			OutOfBounds = 1,
			NotYourPlot = 3,
			UnknownBuilding = 1,
		})
	end)

	it("is refused when there are too many of them", function()
		local session = place.start()
		local player, _, buildClient = newPlayer(session)
		session:run(1)
		local answers: { [string]: number } = {}
		for x = 0, 23 do
			for z = 0, 1 do
				buildClient.place(put("belt", x, z, N)):onAnswer(function(_, reason)
					answers[reason] = (answers[reason] or 0) + 1
				end)
			end
		end
		session:run(0.5)
		expect(answers).toEqual({ Ok = 20, RateLimited = 28 })
		expect(session.server(SIM_SERVICE).refusals(player)).toEqual({ RateLimited = 28 })
		expect(#session.server(SIM_SERVICE).layout(1)).toBe(20)
	end)

	it("can't do what only the server may", function()
		local session = place.start()
		local player, _, buildClient = newPlayer(session)
		session:run(1)
		local simService = session.server(SIM_SERVICE)
		local before = simService.world():hash(1)
		expect(buildClient.batch({ { kind = "SetSpeed", permille = 8000 } }).reason).toBe("BadRequest")
		local actions: { any } = {
			{ kind = "SetSpeed", permille = 8000 },
			{ kind = "Place", typeIndex = 999 },
			{ kind = "Nonsense" },
		}
		for _, action in actions do
			simService.request(player, { requestId = 1, plot = 1, actions = { action } })
		end
		expect(simService.refusals(player)).toEqual({ BadRequest = 3 })
		expect(simService.world():hash(1)).toBe(before)
	end)

	it("knows what is waiting for the next tick", function()
		local session = place.start()
		local player = newPlayer(session)
		session:run(1)
		local simService = session.server(SIM_SERVICE)
		simService.issue(1, { kind = "Place", typeId = "belt", floor = 1, x = 3, z = 3, rot = 0 })
		for id = 1, 2 do
			simService.request(player, {
				requestId = id,
				plot = 1,
				actions = {
					{ kind = "Place", typeIndex = 1, floor = 1, x = 2 + id, z = 3, rot = 0, tier = 1, config = 0 },
				},
			})
		end
		session:run(1)
		expect(simService.refusals(player)).toEqual({ Occupied = 1 })
		expect(#simService.layout(1)).toBe(2)
	end)
end)

describe("somebody else's plot", function()
	it("is mirrored while the camera is near it", function()
		local session = place.start(LAG)
		local _, _, buildA = newPlayer(session)
		local b, simB = newPlayer(session)
		-- Straight up, out of range of everything.
		look(b, 2, 900)
		session:run(1)
		buildA.placeBatch(LINE)
		session:run(5)
		expect(simB.isSubscribed(1)).toBe(false)
		expect(simB.isSubscribed(2)).toBe(true)
		expect(#simB.layout(1)).toBe(4)

		look(b, 1)
		session:run(30)
		expect(simB.isSubscribed(1)).toBe(true)
		expectInStep(simB, 1, 5)
		expect(#simB.layout(1)).toBe(4)

		look(b, 2, 900)
		session:run(8)
		expect(simB.isSubscribed(1)).toBe(true)
		local layouts = watch(simB.layoutChanged)
		session:run(4)
		expect(simB.isSubscribed(1)).toBe(false)
		expect(layouts.last).toEqual({ 1 })
		expect(#simB.layout(1)).toBe(4)
		expect(simB.renderAlpha(1)).toBe(0)

		-- From there, they still see what is built.
		buildA.place(put("belt", 3, 3, E))
		session:run(4)
		expect(#simB.layout(1)).toBe(5)
	end)

	it("sends its layout to players who are far away, every two seconds at most", function()
		local session = place.start(LAG)
		local _, _, buildA = newPlayer(session)
		local b, simB = newPlayer(session)
		look(b, 2, 900)
		session:run(1)
		local layouts = watch(simB.layoutChanged)
		for x = 1, 20 do
			buildA.place(put("belt", x, 2, E))
			session:run(0.5)
		end
		session:run(3)
		expect(#simB.layout(1)).toBe(20)
		expect(layouts.count >= 5 and layouts.count <= 7).toBe(true)
	end)

	it("is known to players who join later", function()
		local session = place.start(LAG)
		local _, _, buildA = newPlayer(session)
		session:run(1)
		buildA.placeBatch(LINE)
		session:run(5)
		local c, simC = newPlayer(session)
		look(c, 2, 900)
		session:run(1)
		expect(simC.plotInfo(1).ownerUserId).toBe(1)
		expect(#simC.layout(1)).toBe(4)
		expect(simC.plotInfo(3)).toBe(nil)
	end)

	it("goes away when its owner leaves", function()
		local session = place.start(LAG)
		local a, _, buildA = newPlayer(session)
		local b, simB = newPlayer(session)
		local simService = session.server(SIM_SERVICE)
		look(b, 1)
		session:run(1)
		buildA.placeBatch(LINE)
		session:run(5)
		local removed = watch(simB.plotRemoved)
		session:leave(a)
		session:run(1)
		expect(removed.count).toBe(1)
		expect(removed.last).toEqual({ 1 })
		expect(simB.isSubscribed(1)).toBe(false)
		expect(simB.plotInfo(1)).toBe(nil)
		expect(simB.layout(1)).toEqual({})
		expect(simService.world().plots[1]).toBe(nil)
		expect(simB.isSubscribed(2)).toBe(true)

		-- The next owner starts again.
		local _, simC, buildC = newPlayer(session)
		session:run(1)
		expect(simB.plotInfo(1).ownerUserId).toBe(3)
		expect(simB.layout(1)).toEqual({})
		buildC.placeBatch(LINE)
		session:run(20)
		expectInStep(simB, 1, 2)
		expectInStep(simC, 1, 2)
	end)
end)

describe("resyncing", function()
	it("puts right a copy that has gone wrong", function()
		local session = place.start(LAG)
		local _, simClient, buildClient = newPlayer(session)
		session:run(1)
		buildClient.placeBatch(LINE)
		session:run(12)
		local loaded = watch(simClient.snapshotLoaded)
		simClient.world():apply(1, { kind = "SetSpeed", permille = 3000 })
		session:run(12)
		local plot = simClient.stats().plots[1]
		expect(plot.mismatches).toBe(1)
		expect(plot.resyncs).toBe(1)
		expect(simClient.stats().resyncs).toBe(1)
		expect(loaded.count).toBe(1)
		expect(plot.lastCheck.mine).toBe(plot.lastCheck.server)
		local before = plot.matches
		session:run(20)
		plot = simClient.stats().plots[1]
		expect(plot.matches >= before + 3).toBe(true)
		expect(plot.resyncs).toBe(1)
	end)

	it("can be asked for, and doesn't jump", function()
		local session = place.start(LAG)
		local _, simClient, buildClient = newPlayer(session)
		session:run(1)
		buildClient.placeBatch(LINE)
		session:run(12)
		local loaded = watch(simClient.snapshotLoaded)
		simClient.resync(1)
		local before = simClient.stats().plots[1].tick
		session:run(3, function()
			local now = simClient.stats().plots[1].tick
			expect(now - before >= 0 and now - before <= 2).toBe(true)
			before = now
		end)
		expect(loaded.count).toBe(1)
		session:run(12)
		expect(simClient.stats().plots[1].mismatches).toBe(0)
	end)

	it("fixes a command that comes too late, and waits longer for the next", function()
		local session = place.start(LAG)
		local _, simClient, buildClient = newPlayer(session)
		session:run(8)
		local delay = simClient.stats().delay
		-- One bad moment on the line.
		session.options = { latency = 1.5 }
		buildClient.placeBatch(LINE)
		session:run(3)
		session.options = LAG
		session:run(6)
		local plot = simClient.stats().plots[1]
		expect(plot.resyncs >= 1).toBe(true)
		expect(plot.lastCheck.mine).toBe(plot.lastCheck.server)
		expect(simClient.stats().delay > delay).toBe(true)
		expect(#simClient.layout(1)).toBe(4)
	end)

	it("holds a snapshot's own hash against the copy it brings, not the one it replaces", function()
		-- What the server places itself comes as a snapshot. One of these is on a tick that has a hash.
		for early = 0, SyncConfig.HASH_TICKS - 1 do
			local session = place.start(LAG)
			local _, simClient = newPlayer(session)
			local simService = session.server(SIM_SERVICE)
			session:run(1 + early / 10)
			expect(#simService.place(1, LINE)).toBe(0)
			session:run(12)
			expectInStep(simClient, 1, 2)
			expect(#simClient.layout(1)).toBe(#LINE)
		end
	end)

	it("can't be asked for too often", function()
		local session = place.start()
		local player = newPlayer(session)
		session:run(1)
		session.sent = { messages = 0, bytes = 0, largest = 0 }
		local client = player.client("build/net/Client")
		for _ = 1, 100 do
			client.RequestResync.fire({ plot = 1 })
		end
		session:run(0.1)
		expect(session.server(SIM_SERVICE).refusals(player)).toEqual({ RateLimited = 94 })
		-- Nobody gets a plot they aren't subscribed to this way.
		session:run(10)
		client.RequestResync.fire({ plot = 2 })
		client.RequestResync.fire({ plot = 77 })
		session:run(1)
	end)

	it("is only sent as often as the limits let a player ask", function()
		local limits: { [string]: { burst: number, perSecond: number } } = {
			Subscribe = SyncConfig.SUBSCRIBE_LIMIT,
			RequestResync = SyncConfig.RESYNC_LIMIT,
		}
		for name, limit in limits do
			local session = place.start()
			local player = newPlayer(session)
			session:run(3)
			local message = session.server("build/net/Server").PlotSnapshot
			local fire, sent = message.fire, 0
			message.fire = function(...)
				sent += 1
				fire(...)
			end
			for _ = 1, 40 do
				player.client("build/net/Client")[name].fire({ plot = 1 })
				session:run(0.1)
			end
			expect(sent > 0 and sent <= limit.burst + 4 * limit.perSecond + 1).toBe(true)
		end
	end)

	it("recovers from a server that stops for a while", function()
		local session = place.start(LAG)
		local _, simClient, buildClient = newPlayer(session)
		session:run(1)
		buildClient.placeBatch(LINE)
		session:run(5)
		local before = session.server(SIM_SERVICE).tick()
		session.now += 3
		session.heartbeat:Fire(3)
		expect(session.server(SIM_SERVICE).tick()).toBe(before + 5)
		expect(session.server(SIM_SERVICE).stats().skippedTicks).toBe(25)
		session:run(30)
		local plot = simClient.stats().plots[1]
		expect(plot.lastCheck.mine).toBe(plot.lastCheck.server)
		expect(math.abs(simClient.stats().serverTick - session.server(SIM_SERVICE).tick()) < 2).toBe(true)
	end)

	it("recovers from a client that stops for a while", function()
		local session = place.start(LAG)
		local player, simClient, buildClient = newPlayer(session)
		session:run(1)
		buildClient.placeBatch(LINE)
		session:run(5)
		-- Messages still arrive, but no frames run.
		local heartbeat = player.heartbeat
		player.heartbeat = { Fire = function() end }
		session:run(60)
		player.heartbeat = heartbeat
		session:run(20)
		local plot = simClient.stats().plots[1]
		expect(plot.lastCheck.mine).toBe(plot.lastCheck.server)
		local stats = simClient.stats()
		expect(stats.serverTick - plot.tick <= stats.delay + 1.1).toBe(true)
	end)
end)

describe("other services", function()
	it("can open a floor in the world and the simulation at once", function()
		local session = place.start(LAG)
		local _, simClient, buildClient = newPlayer(session)
		local simService = session.server(SIM_SERVICE)
		session:run(1)
		simService.unlockFloor(1, 3)
		session:run(1)
		expect(session.plots.getUnlocked(1)).toBe(3)
		expect(simService.world():floors(1)).toBe(3)
		expect(simClient.world():floors(1)).toBe(3)
		expect(simClient.plotInfo(1).unlockedFloors).toBe(3)
		buildClient.place(put("belt", 4, 4, N, { floor = 3 }))
		session:run(10)
		expect(#simService.layout(1)).toBe(1)
		expectInStep(simClient, 1, 1)
		-- The shaft is deeper than the layers there are.
		simService.unlockFloor(1, 7)
		session:run(10)
		expect(simService.world():floors(1)).toBe(6)
		expectInStep(simClient, 1, 3)
	end)

	it("can issue every command", function()
		local session = place.start(LAG)
		local _, simClient = newPlayer(session)
		local simService = session.server(SIM_SERVICE)
		session:run(1)
		local layout = table.clone(LINE)
		table.insert(layout, put("sorter", 4, 4, N, { filter = "sunstone_ore" }))
		expect(simService.issue(1, { kind = "LoadLayout", buildings = layout })).toBe(true)
		session:run(2)
		local drill = simService.world():buildingAt(1, 1, 11, 17).id
		local untilTick = simService.world():tick(1) + 100
		local commands: { any } = {
			{ kind = "Boost", buildingIds = { drill }, permille = 3000, untilTick = untilTick },
			{ kind = "SetNextVariant", drillId = drill, variant = "golden" },
			{ kind = "SetSpeed", permille = 1250 },
		}
		for _, command in commands do
			expect(simService.issue(1, command)).toBe(true)
		end
		session:run(10)
		expect(simService.issue(1, { kind = "ClearItems" })).toBe(true)
		session:run(10)
		expectInStep(simClient, 1, 4)
		expect(simService.issue(1, { kind = "SetNextVariant", drillId = drill, variant = "nonsense" })).toBe(false)
		expect(simService.issue(4, { kind = "ClearItems" })).toBe(false)
	end)
end)

-- A tick works the plot's links out once at most, however many layout changes and clears reach the server in it.
describe("requests that arrive together", function()
	-- Counts how often one side works out links, and the most in any one tick.
	local function counting(links: any): { now: number, most: number }
		local seen = { now = 0, most = 0 }
		local original = links.rebuild
		links.rebuild = function(plot)
			seen.now += 1
			original(plot)
		end
		return seen
	end

	local LINKS = "src/shared/sim/Links"

	-- Runs the session, noting the most rebuilds in a tick. A frame is shorter than a tick, so each has one at most.
	local function watched(session: any, seconds: number, all: { any })
		session:run(seconds, function()
			for _, seen in all do
				seen.most = math.max(seen.most, seen.now)
				seen.now = 0
			end
		end)
	end

	it("cost one rebuild a tick, however a player mixes changes and clears", function()
		local session = place.start()
		local player, simClient, buildClient = newPlayer(session)
		session:run(1)
		local simService = session.server(SIM_SERVICE)
		buildClient.placeBatch(join(LINE, run(2, 5, E, 10)))
		session:run(1)
		local belt = simService.world():buildingAt(1, 1, 11, 5).id
		local server = counting(session.server(LINKS))
		local refusals = 0
		-- As fast as the server takes requests, each as full as it can be.
		for step = 1, 30 do
			for _ = 1, if step == 1 then 10 else 1 do
				local actions: { any } = {}
				for i = 1, 250 do
					local move = { kind = "Move", id = belt, floor = 1, x = 11, z = 5, rot = (step + i) % 4 }
					table.insert(actions, move)
					table.insert(actions, { kind = "ClearBelt", id = belt, whole = i % 2 == 0 })
				end
				buildClient.batch(actions):onAnswer(function(ok)
					refusals += if ok then 0 else 1
				end)
			end
			watched(session, 0.1, { server })
		end
		watched(session, 6, { server })
		expect(refusals).toBe(0)
		expect(server.most).toBe(1)
		expect(simService.refusals(player)).toEqual({})
		expectInStep(simClient, 1, 1)
	end)

	it("all go through when a player is as fast as they can be, and a burst of them lands at once", function()
		local session = place.start()
		local player, simClient, buildClient = newPlayer(session)
		session:run(1)
		local simService = session.server(SIM_SERVICE)
		local world = simService.world()
		local function idAt(x: number, z: number): number
			return world:buildingAt(1, 1, x, z).id
		end
		buildClient.placeBatch(join(LINE, run(0, 0, E, 11), run(0, 2, E, 24), run(0, 6, E, 24)))
		session:run(3)
		local answers: { [string]: number } = {}
		local function sent(request: any)
			request:onAnswer(function(_, reason)
				answers[reason] = (answers[reason] or 0) + 1
			end)
		end
		local server = counting(session.server(LINKS))

		-- A long drag of Belts, a drag that removes a line, an undo that puts it back, and turns, with Clear pressed on a
		-- different Belt in between, all held up and let go at once: the twenty that may come together.
		local removes: { any } = {}
		for x = 0, 23 do
			table.insert(removes, { kind = "Remove", id = idAt(x, 2) })
		end
		sent(buildClient.placeBatch(run(0, 9, E, 24)))
		sent(buildClient.batch(removes))
		sent(buildClient.placeBatch(run(0, 2, E, 24)))
		sent(buildClient.move(idAt(0, 0), 1, 0, 0, S))
		for x = 1, 8 do
			sent(buildClient.clearBelt(idAt(x, 6), x % 2 == 0))
			sent(buildClient.clearBelt(idAt(12, 19), true))
		end
		expect(#world:layout(1)).toBe(#LINE + 11 + 24 + 24)
		watched(session, 1, { server })
		expect(answers).toEqual({ Ok = 20 })
		expect(server.most).toBe(1)
		expect(#world:layout(1)).toBe(#LINE + 11 + 24 + 24 + 24)

		-- Then the Clear tool, ten presses a second for three seconds.
		for press = 1, 30 do
			sent(buildClient.clearBelt(idAt(press % 24, 6), true))
			session:run(0.1)
		end
		session:run(6)
		expect(answers).toEqual({ Ok = 50 })
		expect(simService.refusals(player)).toEqual({})
		expectInStep(simClient, 1, 1)

		-- Past the rate limit, the client is told.
		answers = {}
		for _ = 1, 25 do
			sent(buildClient.clearBelt(idAt(1, 6), true))
		end
		session:run(1)
		expect(answers).toEqual({ Ok = 20, RateLimited = 5 })
	end)

	it("empty the run as it was when the tick began", function()
		local session = place.start()
		local _, _, buildClient = newPlayer(session)
		session:run(1)
		local world = session.server(SIM_SERVICE).world()
		buildClient.placeBatch(LINE)
		session:run(8)
		local function riding(z: number): number
			return world.plots[1].byId[world:buildingAt(1, 1, 12, z).id].lanes[1].n
		end
		local first, last = world:buildingAt(1, 1, 12, 19).id, world:buildingAt(1, 1, 12, 21).id
		world:apply(1, { kind = "SetSpeed", permille = 0 })
		session:run(4)
		for _, id in { first, last } do
			local lane = world.plots[1].byId[id].lanes[1]
			lane.n, lane.pos[1], lane.dat[1], lane.uid[1] = 1, 1, 1024 + 1, id
		end
		expect(riding(19) + riding(21)).toBe(2)
		-- The Belt between them goes in the same tick, but the run is still emptied to its end.
		buildClient.batch({
			{ kind = "Remove", id = world:buildingAt(1, 1, 12, 20).id },
			{ kind = "ClearBelt", id = first, whole = true },
		})
		session:run(0.12)
		expect(riding(19) + riding(21)).toBe(0)
	end)
end)

-- Everybody building everywhere, on a bad line.
it("stays in step through anything", function()
	local session = place.start({ latency = 0.12, jitter = 0.08 })
	local rng = simkit.rng(5)
	local simService = session.server(SIM_SERVICE)
	local clients = {}
	for _ = 1, 3 do
		local player, simClient, buildClient = newPlayer(session)
		table.insert(clients, { player = player, sim = simClient, build = buildClient })
	end
	session:run(1)
	for index = 1, 3 do
		simService.unlockFloor(index, 3)
	end
	local accepted = 0
	for _ = 1, 300 do
		local client = clients[rng(1, 3)]
		if rng(1, 10) == 1 then
			look(client.player, rng(1, 3), if rng(1, 4) == 1 then 900 else 10)
		end
		local index = client.sim.localPlot()
		local world = client.sim.world()
		local ids = {}
		world:forEachBuilding(index, function(building)
			table.insert(ids, building.id)
		end)
		local choice = rng(1, 10)
		local request
		if choice <= 2 then
			request = client.build.placeBatch(run(rng(0, 20), rng(0, 20), rng(0, 3), rng(2, 8), rng(1, 3)))
		elseif choice <= 8 or #ids == 0 then
			local types = { "belt", "splitter", "forge", "drill", "drill", "cracker", "lift", "bridge", "cash_portal" }
			local typeId = types[rng(1, #types)]
			local floor = rng(1, 3)
			local x, z = rng(0, 23), rng(0, 23)
			if typeId == "drill" then
				local nodes = world.catalog.content.floors[floor].nodes
				local node = nodes[rng(1, #nodes)]
				x, z = node.x, node.z
			end
			request = client.build.place(put(typeId, x, z, rng(0, 3), { floor = floor, tier = rng(1, 3) }))
		elseif choice == 9 then
			request = client.build.remove(ids[rng(1, #ids)])
		else
			request = client.build.move(ids[rng(1, #ids)], rng(1, 3), rng(0, 23), rng(0, 23), rng(0, 3))
		end
		request:onAnswer(function(ok)
			accepted += if ok then 1 else 0
		end)
		session:run(0.3)
	end
	session:run(10)
	expect(accepted > 60).toBe(true)
	local checks = 0
	for _, client in clients do
		for _, plot in client.sim.stats().plots do
			expect(plot.mismatches).toBe(0)
			checks += plot.matches
		end
		expect(client.sim.stats().resyncs <= 2).toBe(true)
	end
	expect(checks > 60).toBe(true)
end)
