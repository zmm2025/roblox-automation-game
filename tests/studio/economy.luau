--!strict
-- Plays the start of the game as one player while another looks on: mining, selling, claiming the first quest,
-- paying for a factory, what it earns, and breaking through. Needs two players, and takes a few minutes:
--
--   node tools/studio/cli.mjs test-multiplayer --players 2
--   node tools/studio/cli.mjs studios                          (in another terminal, for the server's id)
--   node tools/studio/cli.mjs exec --studio <server id> --dm Server --file tests/studio/economy.luau
--   node tools/studio/cli.mjs console --studio <server id> --grep Economy
--
-- Not part of the built place. It prints its results to the server's output, because the commands may stop waiting
-- before it's done, and then ends the multiplayer test.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local StudioTestService = game:GetService("StudioTestService")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Prices = require(ReplicatedStorage.Shared.rules.Prices)
local Quests = require(ReplicatedStorage.Shared.content.Quests)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local simDebug = ServerStorage:WaitForChild("SimDebug") :: BindableFunction
local playDebug = ServerStorage:WaitForChild("PlayDebug") :: BindableFunction
local failures: { string } = {}
local passes: { string } = {}

local function check(pass: boolean, description: string)
	table.insert(if pass then passes else failures, description)
	print(`[Economy] {if pass then "ok   " else "FAIL "} {description}`)
end

local function client(player: Player, ...: any): ...any
	return simDebug:Invoke("client", player, ...)
end

-- What the server knows about a player, and what their client shows.
local function state(player: Player): any
	return playDebug:Invoke("state", player)
end

local function cashOf(player: Player): number
	return state(player).data.wallet.cash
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
		task.wait(0.1)
	end
	return true
end

-- Puts a player's character on floor 1 of their plot, at a cell.
local function stand(player: Player, x: number, z: number)
	local character = player.Character or player.CharacterAdded:Wait()
	local plotIndex = player:GetAttribute("PlotIndex") :: number
	character:PivotTo(WorldConfig.cellToWorld(plotIndex, 1, x, z) * CFrame.new(0, 4, 0))
end

-- Presses Claim on the quest card, as the player does once a quest's target is met.
local function claim(player: Player, what: string)
	local offered = waitUntil(5, function()
		return shown(player).order.claimable == true
	end)
	check(offered, `{what} is met, and its card asks {player.Name} to claim it`)
	client(player, "claimQuest")
	-- The finished quest stays up for a moment before the card moves on.
	waitUntil(5, function()
		return not shown(player).order.claimable
	end)
end

local function place(typeId: string, x: number, z: number, rot: number, floor: number?): any
	return { kind = "Place", typeId = typeId, floor = floor or 1, x = x, z = z, rot = rot }
end

local function checkReason(player: Player, commands: { any }, wanted: string, what: string, plotIndex: number?)
	local _, reason = client(player, "request", commands, plotIndex)
	check(reason == wanted, `{what}: {reason}`)
end

local function run()
	waitUntil(60, function()
		return #Players:GetPlayers() >= 2
	end)
	task.wait(5)
	local players = Players:GetPlayers()
	local a, b = players[1], players[2]
	local node = Content.floors[1].nodes[1]
	for _, entry in Content.floors[1].nodes do
		if entry.x == 11 and entry.z == 17 then
			node = entry
		end
	end

	-- With nothing.
	for _, player in players do
		check(
			cashOf(player) == 0 and shown(player).cash == 0,
			`{player.Name} starts with $0, on the server and the HUD`
		)
		check(not shown(player).unlocks.drill, `{player.Name} has no drill`)
	end
	checkReason(a, { place("drill", 11, 17, 2) }, "NotUnlocked", "A drill before it's unlocked is refused")

	-- Mining. The other player is holding the key down too, but with no node in reach.
	stand(a, node.x, node.z - 2)
	stand(b, 11, 11)
	for _, entry in Content.floors[1].nodes do
		local gap = math.max(math.abs(entry.x + 0.5 - 11), math.abs(entry.z + 0.5 - 11)) - 1
		check(gap * WorldConfig.CELL > 14, `{entry.x}, {entry.z} is out of {b.Name}'s reach`)
	end
	task.wait(1)
	client(a, "mine", true)
	client(b, "mine", true)
	local full = waitUntil(15, function()
		return (state(a).bag.sunstone_ore or 0) >= 8
	end)
	client(a, "mine", false)
	client(b, "mine", false)
	task.wait(1)
	local mined = state(a).bag.sunstone_ore or 0
	check(full, `{a.Name} mined {mined} Sunstone`)
	check(shown(a).backpack.count == mined, `the HUD's backpack says {shown(a).backpack.count}`)
	check(cashOf(a) == 0, "mining alone pays nothing")
	check(next(state(b).bag) == nil, `{b.Name} mined nothing from far away`)

	-- Selling, and the first quest.
	stand(a, Content.core.x + 1, Content.core.z - 2)
	local value = 0
	for _, item in Content.items do
		if item.id == "sunstone_ore" then
			value = item.value
		end
	end
	local sold = waitUntil(5, function()
		return cashOf(a) > 0
	end)
	check(sold and cashOf(a) == mined * value, `selling {mined} at ${value} paid ${cashOf(a)}`)
	task.wait(3)
	check(next(state(a).bag) == nil and shown(a).backpack.count == 0, "the backpack is empty again")
	check(shown(a).cash == cashOf(a), `the HUD shows ${shown(a).cash}`)
	check(state(a).data.progress.layers[1].quest == 1, "the first quest waits to be claimed")
	check(not shown(a).unlocks.drill, "and gives nothing before that")
	claim(a, "The first quest")
	check(state(a).data.progress.layers[1].quest == 2, "the first quest is done")
	check(shown(a).ordersCompleted == 1, "the HUD celebrated it")
	check(shown(a).order.goal == (Quests[1][2].goal :: any).count, `the HUD asks for {shown(a).order.goal} next`)
	check(shown(a).unlocks.drill == true and shown(a).unlocks.belt == true, "the drill and the belt are unlocked")
	check(shown(a).sparks > 0, `it gave {shown(a).sparks} Sparks`)

	-- Paying.
	local price = Prices.place("drill", 1, 0)
	local before = cashOf(a)
	checkReason(a, { place("drill", 11, 17, 2) }, "Ok", `A drill for ${price} with ${before} is accepted`)
	check(cashOf(a) == before - price, `it took ${before - cashOf(a)}`)
	local left = cashOf(a)
	checkReason(a, { place("drill", 6, 16, 1) }, "CannotAfford", `A second one with ${left} is refused`)
	check(cashOf(a) == left, "and nothing was charged")
	checkReason(b, { place("belt", 2, 2, 2) }, "NotUnlocked", `{b.Name} still can't place a belt`)
	checkReason(
		b,
		{ place("belt", 12, 19, 2) },
		"NotYourPlot",
		`nor build on {a.Name}'s plot`,
		a:GetAttribute("PlotIndex") :: number
	)
	client(a, "upgrade", "pickaxe_power")
	task.wait(1)
	check(state(a).data.upgrades.pickaxe_power == 1, "an upgrade that isn't on sale yet isn't sold")

	-- The factory.
	checkReason(
		a,
		{ place("belt", 12, 19, 2), place("belt", 12, 20, 2), place("belt", 12, 21, 2) },
		"Ok",
		"Belts to the Core are accepted"
	)
	local earnedFrom, questFrom = cashOf(a), state(a).data.progress.layers[1].sold
	local earned = waitUntil(25, function()
		return cashOf(a) >= earnedFrom + 4 * value
	end)
	check(earned, `the factory earned ${cashOf(a) - earnedFrom} by itself`)
	local counted = state(a).data.progress.layers[1].sold
	check(counted > questFrom, `and took the quest from {questFrom} to {counted}`)
	task.wait(1)
	check(shown(a).cashPerSecond > 0, `the HUD shows ${shown(a).cashPerSecond} a second`)
	check(shown(a).order.progress > 0, `and {shown(a).order.progress} sold`)
	check(cashOf(b) == 0 and shown(b).cash == 0, `{b.Name} still has $0`)
	check(state(b).data.progress.layers[1].quest == 1, `{b.Name} is still on the first quest`)

	-- An upgrade, once a quest puts it on sale.
	while state(a).data.progress.tracks.pickaxe_power == nil do
		playDebug:Invoke("quest", a)
	end
	local cost = Upgrades.price(state(a).data.upgrades, "pickaxe_power")
	if cost and cost.currency == "cash" then
		-- Unless the factory has earned enough for it already.
		if cashOf(a) < cost.amount - 20 then
			client(a, "upgrade", "pickaxe_power")
			task.wait(1)
			check(state(a).data.upgrades.pickaxe_power == 1, "an upgrade they can't afford isn't sold either")
		end
		playDebug:Invoke("cash", a, cost.amount)
		local had = cashOf(a)
		client(a, "upgrade", "pickaxe_power")
		task.wait(1)
		check(state(a).data.upgrades.pickaxe_power == 2, `Pickaxe Power was bought for ${cost.amount}`)
		check(cashOf(a) < had, "and paid for")
		check(shown(a).upgrades.pickaxe_power == 2, "and the shop knows")
	end

	-- The last quest of the layer, with real sales.
	while state(a).data.progress.layers[1].quest < #Quests[1] do
		playDebug:Invoke("quest", a)
	end
	check(state(a).floors == 1, "floor 2 is still closed")
	local last: any = Quests[1][#Quests[1]].goal
	local item = last.item
	if item then
		playDebug:Invoke("ore", a, item, last.count)
	else
		playDebug:Invoke("quest", a)
	end
	claim(a, if item then `Selling {last.count} {item}` else "The last quest")
	check(state(a).floors == 1, "claiming it doesn't open floor 2 by itself")
	check(shown(a).order.ready == true, "the card offers to break through")
	local beforeLast = cashOf(a)
	client(a, "breakThrough")
	local opened = waitUntil(5, function()
		return state(a).floors == 2
	end)
	check(opened, "Break through opened floor 2")
	task.wait(1)
	check(shown(a).deepestFloor == 2, "the HUD shows it")
	local bonus = Content.tuning.breakthroughCash[2]
	check(cashOf(a) >= beforeLast + bonus, `it paid a bonus of ${bonus}`)
	checkReason(a, { place("belt", 4, 4, 2, 2) }, "Ok", "a belt can go on floor 2")
	check(state(b).floors == 1, `{b.Name}'s floor 2 is still closed`)
	check(cashOf(b) == 0, `{b.Name} still has $0`)
end

task.spawn(function()
	xpcall(run, function(message)
		check(false, debug.traceback(tostring(message)))
	end)
	print(`[Economy] {#passes} passed, {#failures} failed`)
	StudioTestService:EndTest({ passed = #failures == 0, failures = failures, checks = passes })
end)
return "Running. The results go to the server's output."
