--!strict
-- Checks that clients' copies of a factory stay the same as the server's, with one player near another's plot. Needs
-- two players or more, and takes about two minutes:
--
--   node tools/studio/cli.mjs test-multiplayer --players 2
--   node tools/studio/cli.mjs studios                          (in another terminal, for the server's id)
--   node tools/studio/cli.mjs exec --studio <server id> --dm Server --file tests/studio/mirror.luau
--   node tools/studio/cli.mjs console --studio <server id> --grep Mirror
--
-- Not part of the built place. It prints its results to the server's output, because the commands may stop waiting
-- before it's done, and then ends the multiplayer test.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Stats = game:GetService("Stats")
local StudioTestService = game:GetService("StudioTestService")

local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

-- The layout from src/server/sim/DebugLayouts.luau to build, and how long to run it.
local LAYOUT = "starter"
local SECONDS = 62

local simDebug = ServerStorage:WaitForChild("SimDebug") :: BindableFunction
local playDebug = ServerStorage:WaitForChild("PlayDebug") :: BindableFunction
local failures: { string } = {}
local passes: { string } = {}

local function check(pass: boolean, description: string)
	table.insert(if pass then passes else failures, description)
	print(`[Mirror] {if pass then "ok   " else "FAIL "} {description}`)
end

local function client(player: Player, ...: any): ...any
	return simDebug:Invoke("client", player, ...)
end

local function plotOf(player: Player): number
	return player:GetAttribute("PlotIndex") :: number
end

-- What the server, or a player's client, knows about a plot.
local function onServer(plotIndex: number): any
	for _, plot in simDebug:Invoke("state").plots do
		if plot.plot == plotIndex then
			return plot
		end
	end
	return nil
end

local function onClient(player: Player, plotIndex: number): any
	for _, plot in client(player, "stats").plots do
		if plot.plot == plotIndex then
			return plot
		end
	end
	return nil
end

-- Waits until a client has checked the server's latest hash, and returns both.
local function latest(player: Player, plotIndex: number): (any, any)
	local deadline = os.clock() + 8
	while true do
		local theirs, ours = onClient(player, plotIndex), onServer(plotIndex)
		local last = theirs and theirs.lastCheck
		if (last and last.tick == ours.hashTick) or os.clock() > deadline then
			return theirs, ours
		end
		task.wait(0.25)
	end
end

local function checkInStep(player: Player, plotIndex: number, least: number)
	local theirs, ours = latest(player, plotIndex)
	local last = theirs and theirs.lastCheck
	check(
		last ~= nil and last.tick == ours.hashTick and last.mine == ours.hash,
		string.format(
			"%s's copy of plot %d is %08x at tick %d, and the server's is %08x at tick %d",
			player.Name,
			plotIndex,
			last and last.mine or 0,
			last and last.tick or 0,
			ours.hash,
			ours.hashTick
		)
	)
	check(theirs.matches >= least, `{player.Name} checked {theirs.matches} hashes of plot {plotIndex}`)
	check(theirs.mismatches == 0, `{theirs.mismatches} of them were different, and {theirs.resyncs} resyncs`)
end

-- Puts a player's character on floor 1 of a plot.
local function stand(player: Player, plotIndex: number)
	local character = player.Character or player.CharacterAdded:Wait()
	character:PivotTo(WorldConfig.cellToWorld(plotIndex, 1, 7, 12) * CFrame.new(0, 4, 0))
end

local function measure(label: string, seconds: number)
	local sent, count = 0, 0
	local deadline = os.clock() + seconds
	local slowest = 0
	simDebug:Invoke("state")
	while os.clock() < deadline do
		sent += Stats.DataSendKbps
		count += 1
		task.wait(0.5)
	end
	local state = simDebug:Invoke("state")
	slowest = state.slowestTickMs
	print(
		string.format(
			"[Mirror] %s: the simulation takes %.3f ms a tick (slowest %.3f ms), and the server sends %.2f KB/s in all",
			label,
			state.tickMs,
			slowest,
			sent / count
		)
	)
end

local function belt(x: number, z: number): any
	return { kind = "Place", typeId = "belt", floor = 1, x = x, z = z, rot = 0 }
end

local function run()
	local deadline = os.clock() + 60
	while #Players:GetPlayers() < 2 and os.clock() < deadline do
		task.wait(0.5)
	end
	workspace:SetAttribute("SimOverlay", true)
	task.wait(5)
	local players = Players:GetPlayers()
	local a, b = players[1], players[2]
	local plotA, plotB = plotOf(a), plotOf(b)
	print(`[Mirror] {a.Name} has plot {plotA}, {b.Name} has plot {plotB}`)
	-- With layer 2 open, what the requests below ask for is unlocked and can be paid for. Breaking through plays a
	-- cinematic that ends by putting the character on the new floor.
	for _, player in { a, b } do
		playDebug:Invoke("layer", player, 2)
	end
	task.wait(2)
	for _, player in { a, b } do
		local over = os.clock() + 30
		while client(player, "store").busy and os.clock() < over do
			task.wait(0.25)
		end
	end
	measure("Before building", 5)

	stand(b, plotA)
	-- What `place` builds comes to the clients as a snapshot. Timed so that the server's next hash is of that same tick:
	-- the clients should compare it with the copy that the snapshot brings, not with the one it replaces.
	local hashed = onServer(plotA).hashTick
	local giveUp = os.clock() + 12
	repeat
		RunService.Heartbeat:Wait()
		local now = simDebug:Invoke("state")
		local isNext = now.tick > hashed and (now.tick + 1 - hashed) % SyncConfig.HASH_TICKS == 0
	until isNext or os.clock() > giveUp
	playDebug:Invoke("place", a, LAYOUT)
	task.wait(3)
	local built = onServer(plotA)
	check(built.buildings > 0, `the server built {built.buildings} buildings on plot {plotA}`)
	check(onClient(b, plotA) ~= nil, `{b.Name} mirrors plot {plotA} while standing on it`)

	print("[Mirror] running")
	task.wait(SECONDS - 20)
	measure(`Running {LAYOUT}`, 20)
	checkInStep(a, plotA, 12)
	checkInStep(b, plotA, 12)
	local now = onServer(plotA)
	local sold = {}
	for item, count in now.sold do
		table.insert(sold, `{count} {item}`)
	end
	check(#sold > 0, `the server sold {table.concat(sold, ", ")}`)
	print(`[Mirror] a snapshot of the plot is {now.snapshotBytes} bytes, with {now.items} items`)

	-- One copy goes wrong.
	local before = onClient(b, plotA)
	client(b, "corrupt", plotA)
	task.wait(12)
	local after = latest(b, plotA)
	check(after.mismatches == before.mismatches + 1, `{b.Name} noticed that their copy of plot {plotA} was wrong`)
	check(after.resyncs == before.resyncs + 1, `{b.Name} resynced once`)
	check(after.lastCheck.mine == after.lastCheck.server, `and it's right again at tick {after.lastCheck.tick}`)
	client(b, "resync", plotA)
	task.wait(6)
	after = latest(b, plotA)
	check(after.resyncs == before.resyncs + 2, `{b.Name} resynced again when told to`)
	check(after.lastCheck.mine == after.lastCheck.server, `and it's still right at tick {after.lastCheck.tick}`)

	-- Requests that the server should refuse.
	playDebug:Invoke("place", b, "line")
	task.wait(1)
	local function reasonFor(list: { any }, plotIndex: number?): string
		local _, reason = client(b, "request", list, plotIndex)
		return reason
	end
	local countA, countB = onServer(plotA).buildings, onServer(plotB).buildings
	local function refused(expected: string, list: { any }, plotIndex: number?)
		local reason = reasonFor(list, plotIndex)
		check(reason == expected, `a bad request was refused with {reason}`)
	end
	refused("Occupied", { belt(3, 3), belt(12, 20) })
	refused("NotYourPlot", { belt(3, 3) }, plotA)
	refused("OutOfBounds", { belt(40, 3) })
	refused("UnknownBuilding", { { kind = "Remove", id = 999 } })
	task.wait(3)
	local answers = client(b, "flood", 40, belt(12, 20))
	check(
		answers.RateLimited ~= nil and answers.RateLimited >= 15,
		`of 40 requests at once, {answers.RateLimited} were over the limit and {answers.Occupied} were checked`
	)
	check(onServer(plotA).buildings == countA and onServer(plotB).buildings == countB, "none of them changed anything")

	-- The first player leaves.
	a:Kick()
	task.wait(4)
	check(onServer(plotA) == nil, `the server stopped plot {plotA} when its owner left`)
	check(table.find(client(b, "known"), plotA) == nil, `and it's gone for {b.Name}`)
	local theirs = latest(b, plotB)
	check(theirs.lastCheck.mine == theirs.lastCheck.server, `{b.Name}'s own plot is still right`)
end

task.spawn(function()
	xpcall(run, function(message)
		table.insert(failures, tostring(message))
		print(`[Mirror] error: {message}`)
	end)
	print(`[Mirror] done: {#passes} passed, {#failures} failed`)
	-- Time to read that, and to take pictures, before everything closes.
	task.wait(25)
	StudioTestService:EndTest({ passed = #failures == 0, failures = failures, checks = passes })
end)
return "running"
