--!strict
-- Takes players through the Core Quests and the Codex, and gives them what those unlock.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Codex = require(ReplicatedStorage.Shared.rules.Codex)
local EconomyService = require(script.Parent.EconomyService)
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local Net = require(ServerScriptService.Net)
local PlayerData = require(script.Parent.PlayerData)
local PlotService = require(script.Parent.Parent.world.PlotService)
local Progress = require(ReplicatedStorage.Shared.rules.Progress)
local Recore = require(ReplicatedStorage.Shared.rules.Recore)
local Signal = require(ReplicatedStorage.Packages.Signal)
local SimService = require(script.Parent.Parent.sim.SimService)
local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)
local TokenBucket = require(script.Parent.Parent.sim.TokenBucket)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)

type Event<T...> = {
	Fire: (self: any, T...) -> (),
	Connect: (self: any, handler: (T...) -> ()) -> { Disconnect: (self: any) -> () },
}

-- What a player has yet to be told.
type News = { progress: boolean, unlocks: boolean, codex: boolean, claiming: TokenBucket.TokenBucket }

local ProgressService = {}

-- Fires with (player, variant) when one of their drills must make a rare variant next.
ProgressService.variantForced = (Signal.new() :: any) :: Event<Player, string>
-- Fires with (player, tier) when their Star Beacon is lit or changes tier.
ProgressService.beaconChanged = (Signal.new() :: any) :: Event<Player, number>

local news: { [Player]: News } = {}

-- Adds items to a player's Codex.
function ProgressService.discover(player: Player, counts: Types.Counts)
	local data, pending = PlayerData.get(player), news[player]
	if data == nil or pending == nil then
		return
	end
	for _, entry in Codex.find(data.codex, counts) do
		pending.unlocks = true
		pending.codex = true
		Net.Reward.fire(player, { kind = "Discovery", item = entry.item, variant = entry.variant })
	end
end

local function finishQuest(player: Player, data: PlayerData.Data, event: any)
	EconomyService.giveSparks(player, event.sparks)
	for _, unlock in event.unlocks do
		if unlock.kind == "upgrade" then
			Upgrades.grant(data.upgrades, unlock)
			EconomyService.upgraded:Fire(player, unlock.id)
		elseif unlock.kind == "recipe" then
			-- Progress has it already. The plot's machines need telling too.
			local plotIndex = PlotService.getPlot(player)
			if plotIndex then
				SimService.issue(plotIndex, { kind = "UnlockRecipe", recipeId = unlock.id })
			end
		end
	end
	-- Ahead of the message about the next quest.
	Net.Reward.fire(player, { kind = "Quest", layer = event.layer, quest = event.quest, sparks = event.sparks })
end

local function countSales(player: Player, counts: Types.Counts)
	local data, pending = PlayerData.get(player), news[player]
	if data == nil or pending == nil then
		return
	end
	ProgressService.discover(player, counts)
	for _, event in Progress.applySales(data.progress, counts) do
		pending.progress = true
		if event.kind == "ForceVariant" then
			ProgressService.variantForced:Fire(player, event.variant)
		elseif event.kind == "GoalComplete" then
			EconomyService.giveSparks(player, event.sparks)
			Net.Reward.fire(player, {
				kind = "Goal",
				layer = event.layer,
				quest = event.quest,
				part = event.part,
				parts = event.parts,
				sparks = event.sparks,
			})
		elseif event.kind == "Finale" then
			EconomyService.giveSparks(player, event.sparks)
			Net.Reward.fire(player, { kind = "Finale", sparks = event.sparks, beacon = event.beacon })
			ProgressService.beaconChanged:Fire(player, event.beacon)
			PlayerData.save(player)
		elseif event.kind == "QuestComplete" then
			pending.unlocks = true
			finishQuest(player, data, event)
		elseif event.kind == "Breakthrough" then
			EconomyService.giveCash(player, event.cash)
			Net.Reward.fire(player, { kind = "Breakthrough", layer = event.layer, cash = event.cash })
			local plotIndex = PlotService.getPlot(player)
			if plotIndex then
				SimService.unlockFloor(plotIndex, data.progress.deepest)
			end
			PlayerData.save(player)
		end
	end
end

local function claim(player: Player, entry: Codex.Entry)
	local data, pending = PlayerData.get(player), news[player]
	if data == nil or pending == nil or not pending.claiming:take(os.clock()) then
		return
	end
	local sparks = Codex.claim(data.codex, entry)
	if sparks then
		pending.unlocks = true
		pending.codex = true
		EconomyService.giveSparks(player, sparks)
		Net.Reward.fire(player, { kind = "Claimed", sparks = sparks })
	end
end

-- Claims every entry found so far, for one token.
local function claimAll(player: Player)
	local data, pending = PlayerData.get(player), news[player]
	if data == nil or pending == nil or not pending.claiming:take(os.clock()) then
		return
	end
	local sparks, claimed = Codex.claimAll(data.codex)
	if #claimed > 0 then
		pending.unlocks = true
		pending.codex = true
		EconomyService.giveSparks(player, sparks)
		Net.Reward.fire(player, { kind = "Claimed", sparks = sparks })
	end
end

-- Finishes a player's current quest, as if they had sold the rest. For testing. Returns whether they had one.
function ProgressService.completeQuest(player: Player): boolean
	local data = PlayerData.get(player)
	local active = data and Progress.active(data.progress)
	if active then
		for id in Lookup.items do
			if Progress.counts(active.goal, id) then
				countSales(player, { [id] = { [Lookup.PLAIN] = active.goal.count - active.sold } })
				return true
			end
		end
	end
	return false
end

-- Telling players -------------------------------------------------------------------------------------------------------

local function tellProgress(player: Player, data: PlayerData.Data)
	local progress = data.progress
	local layer = progress.layers[progress.deepest]
	local active = Progress.active(progress)
	Net.Progress.fire(player, {
		layer = progress.deepest,
		quest = layer.quest,
		sold = layer.sold,
		part = if active then active.part else 1,
		parts = if active then active.parts else 1,
		count = if active then active.goal.count else 0,
		coreCharge = Progress.coreCharge(progress),
	})
end

local function tellUnlocks(player: Player, data: PlayerData.Data)
	local buildings, tiers, upgrades, tracks, recipes = {}, {}, {}, {}, {}
	for id, isUnlocked in data.progress.buildings do
		if isUnlocked then
			table.insert(buildings, id)
		end
	end
	for id, tier in data.progress.tiers do
		table.insert(tiers, { id = id, tier = tier })
	end
	for id, level in data.upgrades do
		table.insert(upgrades, { id = id, level = level })
	end
	for id, level in data.progress.tracks do
		table.insert(tracks, { id = id, level = level })
	end
	for id, isUnlocked in data.progress.recipes do
		if isUnlocked then
			table.insert(recipes, id)
		end
	end
	Net.Unlocks.fire(player, {
		buildings = buildings,
		tiers = tiers,
		upgrades = upgrades,
		tracks = tracks,
		codexLuck = data.progress.codexLuck,
		codexFound = (Codex.count(data.codex)),
		codexTotal = Codex.TOTAL,
		recipes = recipes,
		recores = data.progress.recores,
		recoreReady = Recore.isAvailable(data.progress),
		beacon = data.progress.beacon,
	})
end

-- Tells a player everything about their progress again, soon: after a Recore, say.
function ProgressService.refresh(player: Player)
	local pending = news[player]
	if pending then
		pending.progress = true
		pending.unlocks = true
		pending.codex = true
	end
end

local sinceTold = 0

local function step(dt: number)
	sinceTold += dt
	if sinceTold < SyncConfig.PLAYER_SECONDS then
		return
	end
	sinceTold = 0
	for player, pending in news do
		local data = PlayerData.get(player)
		if data and pending.unlocks then
			pending.unlocks = false
			tellUnlocks(player, data)
		end
		if data and pending.progress then
			pending.progress = false
			tellProgress(player, data)
		end
		if data and pending.codex then
			pending.codex = false
			Net.Codex.fire(player, { items = Codex.pack(data.codex) })
		end
	end
end

function ProgressService.init()
	EconomyService.sold:Connect(countSales)
	EconomyService.upgraded:Connect(function(player)
		local pending = news[player]
		if pending then
			pending.unlocks = true
		end
	end)
	SimService.statsDrained:Connect(function(plotIndex, stats)
		local player = PlotService.getOwner(plotIndex)
		if player and next(stats.produced) then
			ProgressService.discover(player, stats.produced)
		end
	end)
	PlayerData.loaded:Connect(function(player)
		news[player] = {
			progress = true,
			unlocks = true,
			codex = true,
			claiming = TokenBucket.new(SyncConfig.CLAIM_LIMIT, os.clock()),
		}
	end)
	PlayerData.released:Connect(function(player)
		news[player] = nil
	end)
end

function ProgressService.start()
	Net.ClaimReward.on(function(player, message)
		claim(player, { item = message.item, variant = message.variant })
	end)
	Net.ClaimAllRewards.on(claimAll)
	RunService.Heartbeat:Connect(step)
end

return ProgressService
