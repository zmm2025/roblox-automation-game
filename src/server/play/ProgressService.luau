--!strict
-- Takes players through the Core Quests and the Codex, and gives them what those unlock.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Codex = require(ReplicatedStorage.Shared.rules.Codex)
local EconomyService = require(script.Parent.EconomyService)
local FrameProbe = require(script.Parent.Parent.sim.FrameProbe)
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
			-- A quest claimed again after a Recore has unlocked it already.
			local plotIndex = PlotService.getPlot(player)
			if plotIndex and not SimService.world():hasRecipe(plotIndex, unlock.id) then
				SimService.issue(plotIndex, { kind = "UnlockRecipe", recipeId = unlock.id })
			end
		end
	end
	-- Ahead of the message about the next quest.
	Net.Reward.fire(player, { kind = "Quest", layer = event.layer, quest = event.quest, sparks = event.sparks })
end

-- Does what the events from Progress say: pays for them, unlocks, opens floors and tells the player.
local function handle(player: Player, data: PlayerData.Data, pending: News, events: { Progress.Event })
	for _, event in events do
		pending.progress = true
		if event.kind == "ForceVariant" then
			ProgressService.variantForced:Fire(player, event.variant)
		elseif event.kind == "Finale" then
			EconomyService.giveSparks(player, event.sparks)
			Net.Reward.fire(player, { kind = "Finale", sparks = event.sparks, beacon = event.beacon })
			ProgressService.beaconChanged:Fire(player, event.beacon)
			PlayerData.save(player)
		elseif event.kind == "QuestMet" then
			Net.Reward.fire(player, { kind = "QuestMet", layer = event.layer, quest = event.quest })
		elseif event.kind == "QuestComplete" then
			pending.unlocks = true
			finishQuest(player, data, event)
		elseif event.kind == "BreakthroughReady" then
			-- So a rejoin finds it ready, and the button that opens it, rather than the quest again.
			PlayerData.save(player)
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

local function countSales(player: Player, counts: Types.Counts, byHand: boolean?)
	local data, pending = PlayerData.get(player), news[player]
	if data == nil or pending == nil then
		return
	end
	ProgressService.discover(player, counts)
	handle(player, data, pending, Progress.applySales(data.progress, counts, byHand))
end

-- What stands on a player's plot, for a `have` goal.
local function standingOf(player: Player): { Progress.Standing }
	local plotIndex = PlotService.getPlot(player)
	local found: { Progress.Standing } = {}
	if plotIndex and SimService.hasPlot(plotIndex) then
		SimService.world():forEachBuilding(plotIndex, function(building)
			table.insert(found, { typeId = building.typeId, tier = building.tier })
		end)
	end
	return found
end

-- Counts what stands on the plot towards a `have` goal, when the quest under way has one.
local function countHave(player: Player)
	local data, pending = PlayerData.get(player), news[player]
	local goal = data and Progress.haveGoal(data.progress)
	if data == nil or pending == nil or goal == nil then
		return
	end
	handle(player, data, pending, Progress.applyHave(data.progress, Progress.countHave(goal, standingOf(player))))
end

-- Claims a player's Core Quest, if its target is met. Asked for by the player; anything else is ignored. Returns whether
-- it was claimed.
function ProgressService.claimQuest(player: Player): boolean
	local data, pending = PlayerData.get(player), news[player]
	if data == nil or pending == nil or not pending.claiming:take(os.clock()) then
		return false
	end
	local events = Progress.claim(data.progress)
	handle(player, data, pending, events)
	return #events > 0
end

-- Opens the layer that is ready, when the player chooses to go. Returns whether it did.
function ProgressService.breakThrough(player: Player): boolean
	local data, pending = PlayerData.get(player), news[player]
	if data == nil or pending == nil or not pending.claiming:take(os.clock()) then
		return false
	end
	local events = Progress.breakThrough(data.progress)
	handle(player, data, pending, events)
	return #events > 0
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

-- Meets the active quest's goal, as if the player had sold the rest of it, or built the rest of what it asks for.
local function meetGoal(player: Player, data: PlayerData.Data, pending: News, active: Progress.Active)
	if active.goal.kind == "have" then
		handle(player, data, pending, Progress.applyHave(data.progress, active.goal.count))
		return
	end
	for id in Lookup.items do
		if Progress.counts(active.goal, id) then
			countSales(player, { [id] = { [Lookup.PLAIN] = active.goal.count - active.sold } })
			break
		end
	end
end

-- Meets a player's current quest, as if they had sold the rest of its goal, and leaves it for them to claim. One that is
-- met already is claimed. For testing. Returns whether they had one.
function ProgressService.meetQuest(player: Player): boolean
	local data, pending = PlayerData.get(player), news[player]
	local active = data and Progress.active(data.progress)
	if data == nil or pending == nil or active == nil then
		return false
	end
	if active.met then
		handle(player, data, pending, Progress.claim(data.progress))
		return true
	end
	meetGoal(player, data, pending, active)
	return true
end

-- Finishes a player's current quest, as if they had sold the rest of its goal: it is claimed, and if that makes a layer
-- ready, they break through, as if they had pressed every button. For testing. Returns whether they had a quest.
function ProgressService.completeQuest(player: Player): boolean
	local data, pending = PlayerData.get(player), news[player]
	local active = data and Progress.active(data.progress)
	if data == nil or pending == nil or active == nil then
		return false
	end
	if not active.met then
		meetGoal(player, data, pending, active)
	end
	local now = Progress.active(data.progress)
	if now and now.met then
		handle(player, data, pending, Progress.claim(data.progress))
	end
	handle(player, data, pending, Progress.breakThrough(data.progress))
	return true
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
		count = if active then active.goal.count else 0,
		coreCharge = Progress.coreCharge(progress),
		met = active ~= nil and active.met,
		ready = Progress.readyLayer(progress) or 0,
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
		cleared = data.progress.cleared,
		recoreReady = Recore.isAvailable(data.progress),
		beacon = data.progress.beacon,
		veinRate = data.progress.veinRate,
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
		countHave(player)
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
	Net.ClaimQuest.on(function(player)
		ProgressService.claimQuest(player)
	end)
	Net.BreakThrough.on(function(player)
		ProgressService.breakThrough(player)
	end)
	RunService.Heartbeat:Connect(FrameProbe.wrap("progress", step))
end

return ProgressService
