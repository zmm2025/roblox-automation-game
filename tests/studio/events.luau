--!strict
-- Plays Hyper Veins, Rush Quests and every server event with two players: a Hyper Vein that the other player helps
-- with, a Rush Quest done in time, one missed and one left behind by time away, and each event from start to finish,
-- with the meteors and the Giant Geode mined by real pickaxe swings. Needs two players, and takes a few minutes:
--
--   node tools/studio/cli.mjs test-multiplayer --players 2
--   node tools/studio/cli.mjs studios                          (in another terminal, for the server's id)
--   node tools/studio/cli.mjs exec --studio <server id> --dm Server --file tests/studio/events.luau
--   node tools/studio/cli.mjs console --studio <server id> --grep Events
--
-- Not part of the built place. It prints its results to the server's output, because the commands may stop waiting
-- before it's done, and then ends the multiplayer test.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local StudioTestService = game:GetService("StudioTestService")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local simDebug = ServerStorage:WaitForChild("SimDebug") :: BindableFunction
local playDebug = ServerStorage:WaitForChild("PlayDebug") :: BindableFunction
local failures: { string } = {}
local passes: { string } = {}

local function check(pass: boolean, description: string)
	table.insert(if pass then passes else failures, description)
	print(`[Events] {if pass then "ok   " else "FAIL "} {description}`)
end

local function client(player: Player, ...: any): ...any
	return simDebug:Invoke("client", player, ...)
end

local function play(name: string, ...: any): any
	return playDebug:Invoke(name, ...)
end

local function state(player: Player): any
	return play("state", player)
end

-- What the player's screen shows of all this.
local function shown(player: Player): any
	return client(player, "events")
end

local function cashOf(player: Player): number
	return state(player).data.wallet.cash
end

local function sparksOf(player: Player): number
	return state(player).data.wallet.sparks
end

local function waitUntil(seconds: number, condition: () -> boolean): boolean
	local deadline = os.clock() + seconds
	while not condition() do
		if os.clock() > deadline then
			return false
		end
		task.wait(0.1)
	end
	return true
end

local function plotOf(player: Player): number
	return player:GetAttribute("PlotIndex") :: number
end

-- Puts a character on a floor of a plot, at a cell.
local function stand(player: Player, plotIndex: number, floor: number, x: number, z: number)
	local character = player.Character or player.CharacterAdded:Wait()
	character:PivotTo(WorldConfig.cellToWorld(plotIndex, floor, x, z) * CFrame.new(0, 4, 0))
end

-- Puts a character beside something in the world, `studs` from its middle: toward the shaft's middle when `side` is 0,
-- or to one side or the other of it, looking from the middle, when it's 1 or -1.
local function standBeside(player: Player, at: Vector3, studs: number, side: number)
	local character = player.Character or player.CharacterAdded:Wait()
	local inward = -Vector3.new(at.X, 0, at.Z).Unit
	local across = Vector3.new(-inward.Z, 0, inward.X)
	local spot = at + (if side == 0 then inward else across * side) * studs
	character:PivotTo(CFrame.new(spot.X, at.Y + 2, spot.Z))
end

local function bagCount(player: Player): number
	local total = 0
	for _, count in state(player).bag do
		total += count
	end
	return total
end

local function mine(players: { Player }, seconds: number, done: () -> boolean): boolean
	for _, player in players do
		client(player, "mine", true)
	end
	local finished = waitUntil(seconds, done)
	for _, player in players do
		client(player, "mine", false)
	end
	return finished
end

local function strikes(): { any }
	return play("events").strikes
end

local function running(): string?
	local events = play("events")
	return if events.running then events.running.kind else nil
end

-- Hyper Vein, with a neighbour's help ------------------------------------------------------------------------------

local function hyperVein(a: Player, b: Player)
	check(play("hyper", a) == true, "a Hyper Vein starts on demand")
	local vein = state(a).vein.vein
	check(vein ~= nil and vein.node ~= nil, `it's on floor {vein and vein.floor}, node {vein and vein.node}`)
	local shownVein = waitUntil(3, function()
		return shown(a).vein ~= nil and shown(b).veins.veins[tostring(plotOf(a))] ~= nil
	end)
	check(shownVein, "its owner's HUD shows it, and the neighbour can see it")
	local node = Content.floors[vein.floor].nodes[vein.node]
	-- On either side of it: its owner, and the neighbour on the owner's plot.
	stand(a, plotOf(a), vein.floor, node.x, node.z - 2)
	stand(b, plotOf(a), vein.floor, node.x, node.z + Content.nodeSize + 1)
	task.wait(1)
	local bagBefore = bagCount(b)
	local cashBefore = cashOf(b)
	local charged = mine({ a, b }, 20, function()
		return state(a).vein.overcharge ~= nil
	end)
	check(charged, "the fifth hit overcharges the floor")
	check(bagCount(b) > bagBefore or cashOf(b) > cashBefore, `{b.Name}'s help paid them ore too`)
	local overcharge = state(a).vein.overcharge
	check(
		overcharge ~= nil and overcharge.left > Content.handTools.hyperVein.overchargeSeconds - 5,
		`the overcharge lasts {overcharge and math.floor(overcharge.left)} s more`
	)
	local chip = waitUntil(3, function()
		return shown(a).overcharge ~= nil
	end)
	check(chip, "the owner's HUD shows the overcharge chip")
	check(shown(b).veins.overcharges[tostring(plotOf(a))] == vein.floor, "the neighbour sees the floor overcharged")
end

-- Rush Quests -------------------------------------------------------------------------------------------------------

local function sellByHand(player: Player, item: string, count: number)
	play("ore", player, item, count)
	stand(player, plotOf(player), 1, Content.core.x + 1, Content.core.z - 2)
	waitUntil(5, function()
		return bagCount(player) == 0
	end)
end

local function rush(a: Player)
	check(play("rush", a) == true, "a Rush Quest is offered on demand")
	local offer = state(a).rush.active
	check(offer ~= nil, `it asks for {offer and offer.count} {offer and offer.item}`)
	local card = waitUntil(3, function()
		local seen = shown(a).rush
		return seen ~= nil and seen.item == offer.item and seen.count == offer.count
	end)
	check(card, "the card shows it, with its timer")
	local sparks = sparksOf(a)
	sellByHand(a, offer.item, offer.count)
	local won = waitUntil(5, function()
		return state(a).rush.active == nil
	end)
	check(won, "selling them does it")
	local wonCard = waitUntil(3, function()
		local seen = shown(a).rush
		return seen ~= nil and seen.won == true
	end)
	check(wonCard, "the card bursts green")
	check(sparksOf(a) >= sparks + Content.tuning.sparks.rushQuest, "it paid its Sparks")
	check(
		waitUntil(5, function()
			return shown(a).rush == nil
		end),
		"and then goes"
	)

	-- One that runs out.
	check(play("rush", a) == true, "another is offered")
	waitUntil(3, function()
		return shown(a).rush ~= nil
	end)
	local cash, sparksBefore = cashOf(a), sparksOf(a)
	check(play("expireRush", a) == true, "it runs out")
	check(
		waitUntil(3, function()
			local seen = shown(a).rush
			return seen ~= nil and seen.missed == true
		end),
		"the card says so"
	)
	check(
		waitUntil(5, function()
			return shown(a).rush == nil
		end),
		"and then goes, quietly"
	)
	check(cashOf(a) >= cash and sparksOf(a) == sparksBefore, "nothing was taken, and nothing paid")
end

-- Server events -----------------------------------------------------------------------------------------------------

-- A banner waits its turn behind the cards for what the player has just unlocked or found, for up to this long.
local BANNER_SECONDS = 20
-- The banner of the event under way, looked for while the rest of the event is checked.
local announced = { seen = false, over = true }

local function watchBanner(kind: string, player: Player)
	local watch = { seen = false, over = false }
	announced = watch
	local text = (Strings.events :: any)[kind].desc
	task.spawn(function()
		watch.seen = waitUntil(BANNER_SECONDS, function()
			local banner = shown(player).banner
			return banner ~= nil and banner.text == text
		end)
		watch.over = true
	end)
end

-- Waits until no card, reveal or banner has been up for a second, so that an event's banner has the screen.
local function settle(player: Player)
	local quietSince = os.clock()
	waitUntil(40, function()
		if client(player, "store").busy or client(player, "codex").discovery or shown(player).banner then
			quietSince = os.clock()
		end
		return os.clock() - quietSince > 1
	end)
end

local function start(kind: string, a: Player, b: Player)
	settle(a)
	watchBanner(kind, a)
	check(play("event", a, kind) == true, `{kind} starts`)
	local seen = waitUntil(3, function()
		local x, y = shown(a), shown(b)
		return x.event ~= nil and x.event.kind == kind and y.event ~= nil and y.event.kind == kind
	end)
	check(seen, `both players' HUDs count it down`)
end

local function finish(kind: string, a: Player)
	waitUntil(BANNER_SECONDS + 2, function()
		return announced.over
	end)
	check(announced.seen, `{kind} had its banner: {(Strings.events :: any)[kind].desc}`)
	play("event", a, "end")
	local over = waitUntil(3, function()
		local event = shown(a).event
		return running() == nil and event ~= nil and event.kind == nil
	end)
	check(over, `{kind} ends, and the countdown is to the next one`)
end

-- One under way when the player goes away for a while: the server forgets it, and the card mustn't stay behind at 0:00.
local function rushAfterAway(a: Player)
	check(play("rush", a) == true, "a Rush Quest is offered before time away")
	waitUntil(3, function()
		return shown(a).rush ~= nil
	end)
	play("away", a, 90)
	check(
		waitUntil(10, function()
			return shown(a).rush == nil
		end),
		"after time away the old Rush card is gone"
	)
	check(state(a).rush.active == nil, "and the server has none under way")
end

local function goldRush(a: Player, b: Player)
	start("goldRush", a, b)
	check(
		play("events").luck == Content.events.goldRush.luckPermille,
		`luck is x{Content.events.goldRush.luckPermille / 1000}`
	)
	check(
		waitUntil(3, function()
			return shown(a).tinted
		end),
		"the shaft is tinted gold"
	)
	finish("goldRush", a)
	check(play("events").luck == 1000, "luck is back")
end

local function overdrive(a: Player, b: Player)
	start("overdrive", a, b)
	check(#play("events").fast == 0, "it charges before it starts")
	local fast = waitUntil(Content.events.overdrive.chargeSeconds + 3, function()
		return table.find(play("events").fast, plotOf(a)) ~= nil
	end)
	check(fast, "then every plot runs at 2x")
	check(
		waitUntil(3, function()
			return shown(a).overdrive and shown(b).overdrive
		end),
		"and both players' machines show it"
	)
	finish("overdrive", a)
	check(#play("events").fast == 0, "and they run as usual again")
end

local function meteorShower(a: Player, b: Player)
	local sparks = sparksOf(a)
	start("meteorShower", a, b)
	local ours = {}
	for _, strike in strikes() do
		if strike.owner == a.UserId then
			table.insert(ours, strike)
		end
	end
	check(#ours > 0, `{#ours} meteors fell on {a.Name}'s floors`)
	local target = ours[1]
	local drawn = waitUntil(3, function()
		for _, each in shown(a).meteors.strikes do
			if each.id == target.id then
				return true
			end
		end
		return false
	end)
	check(drawn, "and its owner can see them")
	task.wait(1.6)
	standBeside(a, Vector3.new(target.x, target.y, target.z), 4, 0)
	local left = target.left
	local hit = mine({ a }, 10, function()
		for _, strike in strikes() do
			if strike.id == target.id then
				return strike.left < left
			end
		end
		return true
	end)
	check(hit, "swinging at one hits it")
	finish("meteorShower", a)
	check(#strikes() == 0, "the meteors go when it ends")
	check(sparksOf(a) >= sparks + Content.tuning.sparks.serverEvent, "taking part paid Sparks")
end

local function giantGeode(a: Player, b: Player)
	start("giantGeode", a, b)
	local geode
	for _, strike in strikes() do
		if strike.event == "giantGeode" then
			geode = strike
		end
	end
	check(geode ~= nil, "the Giant Geode appears")
	if geode == nil then
		return
	end
	local at = Vector3.new(geode.x, geode.y, geode.z)
	local size = Content.events.giantGeode.sizeStuds
	standBeside(a, at, size / 2 + 3, -1)
	standBeside(b, at, size / 2 + 3, 1)
	task.wait(1.6)
	local sparksA, sparksB = sparksOf(a), sparksOf(b)
	local cracked = mine({ a, b }, 60, function()
		return #strikes() == 0
	end)
	check(cracked, "both players' hits crack it")
	check(sparksOf(a) > sparksA and sparksOf(b) > sparksB, "and both got Sparks for it")
	finish("giantGeode", a)
end

local function run()
	waitUntil(60, function()
		return #Players:GetPlayers() >= 2
	end)
	task.wait(5)
	local players = Players:GetPlayers()
	local a, b = players[1], players[2]
	-- Past the guide, with a factory selling.
	for _, player in players do
		play("layer", player, 2)
		play("place", player, "starter")
	end
	play("event", a, "end")
	-- Breaking through plays a cinematic that ends by putting the character on the new floor.
	task.wait(2)
	for _, player in players do
		waitUntil(30, function()
			return not client(player, "store").busy
		end)
	end
	task.wait(1)

	hyperVein(a, b)
	rush(a)
	goldRush(a, b)
	overdrive(a, b)
	meteorShower(a, b)
	giantGeode(a, b)
	rushAfterAway(a)
end

task.spawn(function()
	xpcall(run, function(message)
		check(false, debug.traceback(tostring(message)))
	end)
	print(`[Events] {#passes} passed, {#failures} failed`)
	StudioTestService:EndTest({ passed = #failures == 0, failures = failures, checks = passes })
end)
return "Running. The results go to the server's output."
