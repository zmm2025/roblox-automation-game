--!strict
-- The Recore: saves a player's floors as blueprints, takes them back to layer 1 for Core Shards, and builds a floor again
-- from its blueprint when they ask.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Blueprints = require(ReplicatedStorage.Shared.rules.Blueprints)
local Content = require(ReplicatedStorage.Shared.content.Content)
local EconomyService = require(script.Parent.EconomyService)
local FrameProbe = require(script.Parent.Parent.sim.FrameProbe)
local Net = require(ServerScriptService.Net)
local PlayerData = require(script.Parent.PlayerData)
local PlotService = require(script.Parent.Parent.world.PlotService)
local Progress = require(ReplicatedStorage.Shared.rules.Progress)
local ProgressService = require(script.Parent.ProgressService)
local Recore = require(ReplicatedStorage.Shared.rules.Recore)
local SavedLayout = require(ReplicatedStorage.Shared.rules.SavedLayout)
local Signal = require(ReplicatedStorage.Packages.Signal)
local SimService = require(script.Parent.Parent.sim.SimService)
local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)
local TokenBucket = require(script.Parent.Parent.sim.TokenBucket)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Vault = require(ReplicatedStorage.Shared.rules.Vault)
local Wire = require(ReplicatedStorage.Shared.net.Wire)

type Event<T...> = {
	Fire: (self: any, T...) -> (),
	Connect: (self: any, handler: (T...) -> ()) -> { Disconnect: (self: any) -> () },
}

local RecoreService = {}

-- Fires with (player) once a Recore has emptied their plot.
RecoreService.recored = (Signal.new() :: any) :: Event<Player>

-- Why a rebuild did nothing.
RecoreService.Reason = table.freeze({
	Ok = "Ok",
	RateLimited = "RateLimited",
	NoBlueprint = "NoBlueprint",
	-- The floor is built already.
	Nothing = "Nothing",
	-- There isn't enough cash for any of it.
	CannotAfford = "CannotAfford",
	-- What is left of it waits for another floor.
	Waits = "Waits",
})

local wire = Wire.new(Content)
local limits: { [Player]: TokenBucket.TokenBucket } = {}
-- Whose rebuild is being worked out.
local busy: { [Player]: boolean } = {}

-- A player's blueprints, by floor.
local function savedOf(data: PlayerData.Data): Blueprints.Saved
	local saved: Blueprints.Saved = {}
	for _, entry in SavedLayout.unpack(data.blueprints) do
		for floor = #saved + 1, entry.floor do
			saved[floor] = {}
		end
		table.insert(saved[entry.floor], entry)
	end
	return saved
end

local function flatten(saved: Blueprints.Saved): { Types.LayoutBuilding }
	local list: { Types.LayoutBuilding } = {}
	for _, floor in saved do
		table.move(floor, 1, #floor, #list + 1, list)
	end
	return list
end

local function sendBlueprints(player: Player, data: PlayerData.Data)
	Net.Blueprints.fire(player, { layout = wire:packLayout(SavedLayout.unpack(data.blueprints)) })
end

local function take(player: Player): boolean
	local limit: TokenBucket.TokenBucket? = limits[player]
	return if limit then limit:take(os.clock()) else false
end

-- Does a Recore for a player, if they can have one. Returns the Core Shards it paid, or nil.
function RecoreService.recore(player: Player): number?
	local data, plotIndex = PlayerData.get(player), PlotService.getPlot(player)
	if
		data == nil
		or plotIndex == nil
		or not SimService.hasPlot(plotIndex)
		or not Recore.isAvailable(data.progress)
	then
		return nil
	end
	local at = os.clock()
	local function lap(stage: string)
		local now = os.clock()
		FrameProbe.add(stage, now - at)
		at = now
	end
	local saved = Blueprints.capture(SimService.layout(plotIndex), savedOf(data))
	data.blueprints = SavedLayout.pack(flatten(saved))
	-- Offline cash still waiting was earned before this Recore, so it counts towards the Core Shards and then goes with
	-- the rest. Left in the Vault, it could be claimed after, to start the new run rich.
	EconomyService.giveCash(player, Vault.claim(data.vault))
	local shards = Recore.apply(data.wallet, data.progress, data.upgrades)
	lap("recore.blueprints")

	SimService.resetPlot(plotIndex)
	lap("recore.reset")
	for _, command in Progress.recipeCommands(data.progress) do
		SimService.issue(plotIndex, command)
	end
	EconomyService.restart(player)
	PlotService.sendHome(player)
	Net.Reward.fire(player, { kind = "Recored", shards = shards, recores = data.progress.recores })
	sendBlueprints(player, data)
	lap("recore.tell")
	ProgressService.refresh(player)
	RecoreService.recored:Fire(player)
	if data.progress.beacon > 0 then
		ProgressService.beaconChanged:Fire(player, data.progress.beacon)
	end
	lap("recore.listeners")
	PlayerData.save(player)
	lap("recore.save")
	return shards
end

local function rebuild(player: Player, floor: number): (string, number, number)
	local Reason = RecoreService.Reason
	local data, plotIndex = PlayerData.get(player), PlotService.getPlot(player)
	if data == nil or plotIndex == nil then
		return Reason.NoBlueprint, 0, 0
	end
	local saved = savedOf(data)
	if saved[floor] == nil or #saved[floor] == 0 then
		return Reason.NoBlueprint, 0, 0
	end
	local blueprints = data.blueprints
	local plan = SimService.planRebuild(plotIndex, saved, floor, data.upgrades, data.progress.recipes, data.wallet.cash)
	if plan == nil or PlayerData.get(player) ~= data or data.blueprints ~= blueprints then
		-- They left, or did a Recore, while it was being worked out.
		return Reason.Nothing, 0, 0
	elseif #plan.commands > 0 then
		local reason = SimService.requestFor(player, plotIndex, plan.commands)
		if reason == Reason.Ok then
			return reason, plan.built, plan.price
		end
		return reason, 0, math.max(plan.price - data.wallet.cash, 0)
	elseif plan.next then
		return Reason.CannotAfford, 0, math.max(plan.next - data.wallet.cash, 0)
	elseif plan.waitsFor then
		return Reason.Waits, plan.waitsFor, 0
	end
	return Reason.Nothing, 0, 0
end

-- Builds as much of a floor's blueprint as a player can pay for. Returns a Reason, how many buildings it put down
-- or upgraded, and what they cost. Clearing one out of the way, or setting a filter or a channel, isn't one more. With
-- CannotAfford, the cost is how much is missing for the next part of it, and with Waits, the count is the floor it
-- waits for. May take a few frames.
function RecoreService.rebuild(player: Player, floor: number): (string, number, number)
	if busy[player] then
		return RecoreService.Reason.RateLimited, 0, 0
	end
	busy[player] = true
	local ok, reason, count, cash = pcall(rebuild, player, floor)
	busy[player] = nil
	if not ok then
		error(reason, 0)
	end
	return reason, count, cash
end

local function answerRebuild(player: Player, floor: number)
	local reason, changes, cash = RecoreService.Reason.RateLimited, 0, 0
	if take(player) then
		reason, changes, cash = RecoreService.rebuild(player, floor)
	end
	local ok = reason == RecoreService.Reason.Ok
	Net.RebuildResult.fire(player, { floor = floor, ok = ok, reason = reason, changes = changes, cash = cash })
end

function RecoreService.init()
	PlayerData.loaded:Connect(function(player, data)
		limits[player] = TokenBucket.new(SyncConfig.REBUILD_LIMIT, os.clock())
		if #data.blueprints > 0 then
			sendBlueprints(player, data)
		end
	end)
	PlayerData.released:Connect(function(player)
		limits[player] = nil
	end)
end

function RecoreService.start()
	Net.Recore.on(FrameProbe.wrap("net.recore", function(player)
		if take(player) then
			RecoreService.recore(player)
		end
	end))
	Net.RebuildFloor.on(FrameProbe.wrap("net.rebuild", function(player, message)
		answerRebuild(player, message.floor)
	end))
end

return RecoreService
