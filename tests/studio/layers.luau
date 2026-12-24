--!strict
-- Plays layers 4 to 6 as one player, from the debug shortcuts: a quest with several goals, the Recore and what it
-- keeps, building a floor again from its blueprint, a boosted recipe, a Sorter's filter, a Generator, the most power,
-- a pair of tubes, and the finale. Takes a few minutes:
--
--   node tools/studio/cli.mjs play start
--   node tools/studio/cli.mjs exec --dm Server --file tests/studio/layers.luau
--   node tools/studio/cli.mjs console --grep Layers
--   node tools/studio/cli.mjs play stop
--
-- Not part of the built place. It prints its results to the server's output, because the command may stop waiting
-- before it's done.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Quests = require(ReplicatedStorage.Shared.content.Quests)
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local simDebug = ServerStorage:WaitForChild("SimDebug") :: BindableFunction
local playDebug = ServerStorage:WaitForChild("PlayDebug") :: BindableFunction
local failures: { string } = {}
local passes: { string } = {}

local function check(pass: boolean, description: string)
	table.insert(if pass then passes else failures, description)
	print(`[Layers] {if pass then "ok   " else "FAIL "} {description}`)
end

local function client(player: Player, ...: any): ...any
	return simDebug:Invoke("client", player, ...)
end

local function state(player: Player): any
	return playDebug:Invoke("state", player)
end

local function shown(player: Player): any
	return client(player, "store")
end

local function waitUntil(seconds: number, condition: () -> boolean): boolean
	local deadline = os.clock() + seconds
	while not condition() do
		if os.clock() > deadline then
			return false
		end
		task.wait(0.25)
	end
	return true
end

-- How many of an item the player's factory has sold since the server started.
local function soldOf(player: Player, item: string): number
	local plotIndex = state(player).plot
	for _, plot in simDebug:Invoke("state").plots do
		if plot.plot == plotIndex then
			return plot.sold[item] or 0
		end
	end
	return 0
end

local function stand(player: Player, floor: number, x: number, z: number)
	local character = player.Character or player.CharacterAdded:Wait()
	local plotIndex = player:GetAttribute("PlotIndex") :: number
	character:PivotTo(WorldConfig.cellToWorld(plotIndex, floor, x, z) * CFrame.new(0, 4, 0))
end

local function buildingAt(player: Player, floor: number, x: number, z: number): any
	for _, building in state(player).buildings do
		if building.floor == floor and building.x == x and building.z == z then
			return building
		end
	end
	return nil
end

-- Builds a test factory for nothing, on an empty plot.
local function layout(player: Player, name: string)
	playDebug:Invoke("clear", player)
	task.wait(1)
	local left = playDebug:Invoke("place", player, name)
	task.wait(1)
	check(left == 0, `the {name} factory was built ({left} left over)`)
end

-- Completes the quests of the layer the player is on, and stops at the breakthrough, so the next layer's are left.
local function finishLayer(player: Player)
	local layer = state(player).data.progress.deepest
	for _ = 1, 40 do
		if not playDebug:Invoke("quest", player) or state(player).data.progress.deepest > layer then
			return
		end
	end
end

local function run()
	waitUntil(60, function()
		return #Players:GetPlayers() >= 1
	end)
	task.wait(4)
	local a = Players:GetPlayers()[1]
	local plotIndex = a:GetAttribute("PlotIndex") :: number

	-- Layer 4, and a quest that asks for a building.
	playDebug:Invoke("layer", a, 4)
	while state(a).data.progress.layers[4].quest < 3 do
		playDebug:Invoke("quest", a)
	end
	task.wait(2)
	local order = shown(a).order
	local quest = Quests[4][3]
	check(state(a).floors == 4 and shown(a).deepestFloor == 4, "layer 4 is open")
	check(
		order and order.titleKey == "have" and order.itemId == (quest.goal :: any).id,
		`the card asks for {order and order.goal} {order and order.itemId}`
	)

	-- The Recore.
	finishLayer(a)
	task.wait(2)
	check(shown(a).recore.ready == true, "the Recore is offered once layer 4 is done")
	playDebug:Invoke("cash", a, 5000)
	playDebug:Invoke("place", a, "line")
	task.wait(2)
	local before = state(a).data
	local sparks = before.wallet.sparks
	-- More in the backpack than the Bigger Bag it goes back to holds.
	playDebug:Invoke("ore", a, "sunstone_ore", shown(a).backpack.capacity + 5)
	-- The quest cards from rushing through the layers would hold the Recore's card back for a minute or more.
	local clear = 0
	waitUntil(60, function()
		if shown(a).moment == nil then
			-- The next card comes a moment after the last goes.
			clear += 1
			task.wait(1)
			return clear >= 3
		end
		clear = 0
		client(a, "dismissMoment")
		task.wait(0.3)
		return false
	end)
	client(a, "recore")
	check(
		waitUntil(10, function()
			return state(a).data.progress.recores == 1
		end),
		"the Recore button did a Recore"
	)
	-- Before the finale there is no Star Beacon: the Recore shows the Core growing and its own celebration, and never
	-- the finale's title or a Beacon. Its card waits for the Core's cinematic and any cards before it.
	local litEarly, celebrated, playedCore = false, false, false
	waitUntil(20, function()
		local seen = shown(a)
		if seen.finale then
			playedCore = true
			litEarly = litEarly or seen.finale.lit == true or seen.finale.tier ~= 0
		end
		if seen.moment and string.find(seen.moment.title, "Recore") then
			celebrated = true
		end
		return celebrated and playedCore
	end)
	check(not litEarly, "the first Recore never says the Star Core is lit, nor shows a Beacon")
	check(playedCore, "it shows the Core Drill growing")
	check(celebrated, "and celebrates the Recore")
	local rim = client(a, "rim")
	local beacon = rim and rim.beacons and rim.beacons[tostring(plotIndex)]
	check(beacon == nil or (beacon.tier or 0) == 0, "there is no Beacon on the Top Level yet")
	task.wait(1)
	local after = state(a).data
	check(after.progress.deepest == 1 and state(a).floors == 1, "it went back to layer 1, with the other floors shut")
	check(after.wallet.cash == Content.tuning.startingCash, `cash went back to ${after.wallet.cash}`)
	check(after.wallet.sparks == sparks, "Sparks were kept")
	check(
		after.wallet.shards > 0 and shown(a).shards == after.wallet.shards,
		`it paid {after.wallet.shards} Core Shards`
	)
	check(#state(a).layout == 0, "the plot is empty")
	check(#after.blueprints > 0 and #after.blueprints[1] > 0, "floor 1 was saved as a blueprint")
	check(shown(a).recore.count == 1, "the HUD knows")
	local bag = shown(a).backpack
	check(bag.count == 0, `the Recore emptied the backpack, which holds {bag.count} of {bag.capacity}`)
	check(after.progress.tracks.pickaxe_power ~= nil, "unlocks were kept")
	local smaller = math.ceil((Quests[1][1].goal :: any).count * Content.tuning.recore.questPermille / 1000)
	check(
		shown(a).order.goal == smaller,
		`the first quest asks for {shown(a).order.goal}, not {Quests[1][1].goal.count}`
	)

	-- The blueprint.
	stand(a, 1, 12, 12)
	playDebug:Invoke("cash", a, 100_000)
	task.wait(2)
	local rebuild = shown(a).rebuild
	check(rebuild == nil, "no rebuild is offered outside build mode")
	client(a, "rebuild", 1)
	check(
		waitUntil(5, function()
			return buildingAt(a, 1, 11, 17) ~= nil
		end),
		"Rebuild Floor put the drill back"
	)
	check(#state(a).layout == #after.blueprints[1], `and all {#after.blueprints[1]} parts`)

	-- Layer 5, and a boosted recipe.
	playDebug:Invoke("layer", a, 5)
	task.wait(1)
	check(state(a).floors == 5, "layer 5 opens after a Recore")
	while state(a).data.progress.layers[5].quest < 3 do
		playDebug:Invoke("quest", a)
	end
	task.wait(2)
	check(shown(a).recipes.boost_volt_coil == true, "the HUD knows Double Volt Coils is unlocked")
	stand(a, 5, 6, 20)
	layout(a, "boost")
	local coils = soldOf(a, "volt_coil")
	check(
		waitUntil(60, function()
			return soldOf(a, "volt_coil") > coils
		end),
		"the Assembler makes Volt Coils with the boosted recipe"
	)

	-- A Sorter's filter, and a Generator. The filter starts on Bolt Crystals, and is changed before the Drill, which
	-- digs three Voltite first, has made one.
	layout(a, "sorter")
	local sorter = buildingAt(a, 5, 12, 18)
	local voltite = Settings.filterConfig("voltite_ore")
	local _, set = client(a, "request", { { kind = "Configure", id = sorter and sorter.id or 0, config = voltite } })
	check(set == "Ok", `setting the Sorter to Voltite: {set}`)
	task.wait(30)
	local power = shown(a).power
	check(power ~= nil and power.boost == 0, "a Generator fed only Voltite stays cold")
	local bolt = Settings.filterConfig("bolt_crystal")
	local _, reason = client(a, "request", { { kind = "Configure", id = sorter and sorter.id or 0, config = bolt } })
	check(reason == "Ok", `setting the Sorter to Bolt Crystals: {reason}`)
	local _, bad = client(a, "request", { { kind = "Configure", id = sorter and sorter.id or 0, config = 9999 } })
	check(bad == "BadConfig", `a filter that isn't an item is refused: {bad}`)
	check(
		waitUntil(60, function()
			local now = shown(a).power
			return now ~= nil and now.boost > 0
		end),
		"once it sends Bolt Crystals ahead, the Generator burns them and adds speed"
	)

	-- The most power.
	layout(a, "power")
	check(
		waitUntil(90, function()
			local now = shown(a).power
			return now ~= nil and now.boost >= now.max
		end),
		"seven Generators reach the most power"
	)
	task.wait(1)
	check(shown(a).surges == 1, `the surge played once ({shown(a).surges})`)

	-- Layer 6, and tubes.
	finishLayer(a)
	check(
		state(a).data.progress.layers[5].quest > #Quests[5],
		"every layer 5 quest is claimed, with Break through waiting"
	)
	check(playDebug:Invoke("layer", a, 6) == true, "/layer 6 presses Break through then")
	task.wait(1)
	check(state(a).floors == 6, "layer 6 opens")
	stand(a, 6, 6, 20)
	layout(a, "tubes")
	local ore = soldOf(a, "voltite_ore")
	check(
		waitUntil(60, function()
			return soldOf(a, "voltite_ore") >= ore + 5
		end),
		"Voltite from floor 5 reaches floor 6's Core up the tubes"
	)

	-- The finale.
	check(state(a).data.progress.beacon == 0, "the Star Beacon isn't lit before layer 6 is done")
	finishLayer(a)
	local function beaconOf(): any
		return client(a, "rim").beacons[tostring(plotIndex)]
	end
	check(
		waitUntil(5, function()
			local finale = shown(a).finale
			return finale ~= nil
		end),
		"the finale plays"
	)
	check(
		waitUntil(5, function()
			local finale = shown(a).finale
			return finale ~= nil and finale.canSkip
		end),
		"and can be skipped after a moment"
	)
	client(a, "skipFinale")
	check(
		waitUntil(4, function()
			return shown(a).finale == nil
		end),
		"skipping it gives the player back their camera at once"
	)
	local reward = shown(a).finaleReward
	check(reward ~= nil and reward.sparks > 0, "the card shows the Sparks it gave")
	check(state(a).data.progress.beacon == 1, "the finale lit the Star Beacon")
	local lit = beaconOf()
	check(lit ~= nil and lit.tier == 1 and not lit.growing, "it stands lit on the Top Level, whole even when skipped")
	check(shown(a).recore.beacon == 1, "the HUD knows")
	local sparksAfter = state(a).data.wallet.sparks
	check(playDebug:Invoke("quest", a) == false, "there is nothing after the finale")
	task.wait(1)
	check(state(a).data.wallet.sparks == sparksAfter, "and it paid only once")
	local wasHeight = if lit then lit.height else 0
	client(a, "recore")
	check(
		waitUntil(5, function()
			return shown(a).finale ~= nil
		end),
		"the Recore shows the Core and the Beacon growing"
	)
	check(
		waitUntil(15, function()
			return shown(a).finale == nil
		end),
		"and gives the camera back by itself"
	)
	check(state(a).data.progress.beacon == 2, "the next Recore grows the Beacon")
	local grown = beaconOf()
	local height = if grown then grown.height else 0
	check(grown ~= nil and grown.tier == 2 and height > wasHeight, `to {height} studs high from {wasHeight}`)
	local wasWidth = if lit then lit.width else 0
	local width = if grown then grown.width else 0
	check(width > wasWidth and height / width <= 4, `and {width} studs wide from {wasWidth}`)
	local core = client(a, "rim").cores[tostring(plotIndex)]
	local recores = state(a).data.progress.recores
	check(
		core ~= nil and core.level == math.min(recores, 5) and core.target == core.level,
		`and the Core Drill grew a step, to {core and core.level} for {recores} Recores`
	)
end

task.spawn(function()
	xpcall(run, function(message)
		check(false, debug.traceback(tostring(message)))
	end)
	print(`[Layers] {#passes} passed, {#failures} failed`)
end)
return "Running. The results go to the server's output."
