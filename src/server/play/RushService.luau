--!strict
-- Rush Quests: every few minutes each player is offered a timed quest to sell more of something their factory makes,
-- for cash and Sparks. It's never offered while the guide is still teaching layer 1, and missing one costs nothing.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local EconomyService = require(script.Parent.EconomyService)
local FrameProbe = require(script.Parent.Parent.sim.FrameProbe)
local Fresh = require(script.Parent.Parent.sim.Fresh)
local Net = require(ServerScriptService.Net)
local PlayerData = require(script.Parent.PlayerData)
local PlotService = require(script.Parent.Parent.world.PlotService)
local RecoreService = require(script.Parent.RecoreService)
local Rush = require(ReplicatedStorage.Shared.rules.Rush)
local SimService = require(script.Parent.Parent.sim.SimService)
local Strikes = require(ReplicatedStorage.Shared.rules.Strikes)
local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)
local Types = require(ReplicatedStorage.Shared.sim.Types)

type Runner = {
	rush: Rush.State,
	tally: Rush.Tally,
	-- Since when the factory has been selling: when they joined, or their last Recore.
	since: number,
	-- Progress not yet told.
	unsent: boolean,
}

local STEP_SECONDS = 0.5
-- The layer the guide teaches. Its quests come first, the first time through.
local GUIDE_LAYER = 1

local RushService = {}

local runners: { [Player]: Runner } = {}

local function serverTime(at: number): number
	return workspace:GetServerTimeNow() + at - os.clock()
end

-- Whether the guide is busy with the player: on layer 1, before their first breakthrough or Recore.
local function guideBusy(player: Player): boolean
	local data = PlayerData.get(player)
	return data == nil or data.progress.deepest <= GUIDE_LAYER and data.progress.recores == 0
end

local function handle(player: Player, change: Rush.Change?)
	if change == nil then
		return
	end
	local offer = change.offer
	if change.kind == "Offered" then
		Net.Rush.fire(
			player,
			{
				kind = "Offered",
				item = offer.item,
				count = offer.count,
				sold = offer.sold,
				endsAt = serverTime(offer.endsAt),
				cash = offer.cash,
				sparks = offer.sparks,
			} :: any
		)
	elseif change.kind == "Won" then
		EconomyService.giveCash(player, offer.cash)
		EconomyService.giveSparks(player, offer.sparks)
		Net.Rush.fire(player, { kind = "Won", cash = offer.cash, sparks = offer.sparks } :: any)
	elseif change.kind == "Missed" then
		Net.Rush.fire(player, { kind = "Missed" } :: any)
	elseif change.kind == "Progress" then
		local runner = runners[player]
		if runner then
			runner.unsent = true
		end
	end
end

local function step(player: Player, runner: Runner, now: number)
	if runner.unsent and runner.rush.active then
		runner.unsent = false
		Net.Rush.fire(player, { kind = "Progress", sold = runner.rush.active.sold } :: any)
	end
	-- One for something the factory has stopped making can't be done.
	if Rush.stalled(runner.rush, now, Rush.selling(runner.tally, now)) then
		handle(player, Rush.drop(runner.rush, now))
		return
	end
	local rates = Rush.rates(runner.tally, now, runner.since, true)
	-- A pace measured while the factory ran fast would ask for too many, and pay too much.
	local canOffer = not guideBusy(player) and Rush.settled(now, EconomyService.boostedUntil(player))
	handle(player, Rush.step(runner.rush, now, canOffer, rates, EconomyService.cashPerSecond(player)))
end

-- Offers a player a Rush Quest now, for testing. With nothing being sold, it asks for their deepest layer's ore.
function RushService.offer(player: Player): boolean
	local runner, data = runners[player], PlayerData.get(player)
	if runner == nil or data == nil then
		return false
	end
	local now = os.clock()
	local rates = Rush.rates(runner.tally, now, runner.since, true)
	if next(rates) == nil then
		local ore = Strikes.oreOf(data.progress.deepest)
		rates = if ore then { [ore] = 0.1 } else {}
	end
	local change = Rush.force(runner.rush, now, rates, EconomyService.cashPerSecond(player))
	handle(player, change)
	return change ~= nil
end

-- What a player's Rush Quest is doing, for tests.
function RushService.state(player: Player): any
	local runner = runners[player]
	if runner == nil then
		return nil
	end
	local active = runner.rush.active
	return {
		nextIn = runner.rush.nextAt - os.clock(),
		count = runner.rush.count,
		active = if active
			then { item = active.item, count = active.count, sold = active.sold, left = active.endsAt - os.clock() }
			else nil,
	}
end

-- Ends a player's Rush Quest now, as if time had run out. For testing.
function RushService.expire(player: Player): boolean
	local runner = runners[player]
	local active = runner and runner.rush.active
	if runner == nil or active == nil then
		return false
	end
	active.endsAt = os.clock()
	step(player, runner, os.clock())
	return true
end

-- Finishes a player's Rush Quest now, as if the rest had just sold. For testing.
function RushService.win(player: Player): boolean
	local runner = runners[player]
	local active = runner and runner.rush.active
	if runner == nil or active == nil then
		return false
	end
	handle(player, Rush.count(runner.rush, { [active.item] = { plain = active.count - active.sold } }))
	return true
end

local sinceStepped = 0

function RushService.init()
	PlayerData.loaded:Connect(function(player)
		local now = os.clock()
		runners[player] = {
			rush = Rush.new(Fresh.number(), now),
			tally = Rush.newTally(now),
			since = now,
			unsent = false,
		}
		-- None is under way now. A client still showing one from before (after a rejoin in Studio's time-away test)
		-- puts it away.
		Net.Rush.fire(player, { kind = "Missed" } :: any)
	end)
	PlayerData.released:Connect(function(player)
		runners[player] = nil
	end)
	-- What the factory sells is what Rush Quests ask for more of.
	SimService.statsDrained:Connect(function(plotIndex: number, stats: Types.Stats)
		local player = PlotService.getOwner(plotIndex)
		local runner = player and runners[player]
		if runner and next(stats.soldCount) then
			Rush.tally(runner.tally, os.clock(), stats.soldCount)
		end
	end)
	-- Sales by belt and by hand both count.
	EconomyService.sold:Connect(function(player, counts)
		local runner = runners[player]
		if runner then
			handle(player, Rush.count(runner.rush, counts))
		end
	end)
	-- The factory has gone, so one under way would be out of reach.
	RecoreService.recored:Connect(function(player)
		local runner = runners[player]
		if runner == nil then
			return
		end
		local now = os.clock()
		runner.tally = Rush.newTally(now)
		runner.since = now
		handle(player, Rush.drop(runner.rush, now))
	end)
end

function RushService.start()
	RunService.Heartbeat:Connect(FrameProbe.wrap("rush", function(dt)
		sinceStepped += dt
		if sinceStepped < math.max(STEP_SECONDS, SyncConfig.PLAYER_SECONDS) then
			return
		end
		sinceStepped = 0
		local now = os.clock()
		for player, runner in runners do
			step(player, runner, now)
		end
	end))
end

return RushService
