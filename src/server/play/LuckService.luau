--!strict
-- Puts rare variants on what players' drills dig up.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Codex = require(ReplicatedStorage.Shared.rules.Codex)
local EventService = require(script.Parent.EventService)
local Friends = require(script.Parent.Friends)
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local Luck = require(ReplicatedStorage.Shared.rules.Luck)
local Net = require(ServerScriptService.Net)
local PlayerData = require(script.Parent.PlayerData)
local PlotService = require(script.Parent.Parent.world.PlotService)
local Progress = require(ReplicatedStorage.Shared.rules.Progress)
local ProgressService = require(script.Parent.ProgressService)
local SimService = require(script.Parent.Parent.sim.SimService)

type Fortune = {
	clock: Luck.Clock,
	-- Variants waiting for a drill to be running.
	waiting: { string },
}

local STEP_SECONDS = 1

local LuckService = {}

local fortunes: { [Player]: Fortune } = {}

-- The drills on a plot that are digging, in order.
local function activeDrills(plotIndex: number): { number }
	local world = SimService.world()
	local drills: { number } = {}
	world:forEachBuilding(plotIndex, function(building)
		if Lookup.buildings[building.typeId].kind == "drill" then
			if world:view(plotIndex, building.id) == "Working" then
				table.insert(drills, building.id)
			end
		end
	end)
	table.sort(drills)
	return drills
end

-- How lucky a player is, in permille.
local function luckOf(player: Player, data: PlayerData.Data): number
	local _, claimed = Codex.count(data.codex)
	return Luck.permille({
		codexEntries = if data.progress.codexLuck then claimed else 0,
		friends = Friends.count(player),
		eventPermille = EventService.luckPermille(),
	})
end

local function roll(player: Player, fortune: Fortune, data: PlayerData.Data, plotIndex: number)
	local drills = activeDrills(plotIndex)
	local waiting = fortune.waiting
	if Progress.variantsOpen(data.progress) then
		local due = Luck.step(fortune.clock, STEP_SECONDS, luckOf(player, data), #drills > 0)
		table.move(due, 1, #due, #waiting + 1, waiting)
	end
	if #drills == 0 then
		return
	end
	fortune.waiting = {}
	for _, variant in waiting do
		local drillId = drills[Luck.pick(fortune.clock, #drills)]
		if SimService.issue(plotIndex, { kind = "SetNextVariant", drillId = drillId, variant = variant }) then
			Net.Reward.fire(player, { kind = "Variant", variant = variant })
		end
	end
end

local sinceRolled = 0

local function step(dt: number)
	sinceRolled += dt
	if sinceRolled < STEP_SECONDS then
		return
	end
	sinceRolled -= STEP_SECONDS
	for player, fortune in fortunes do
		local data, plotIndex = PlayerData.get(player), PlotService.getPlot(player)
		if data and plotIndex then
			roll(player, fortune, data, plotIndex)
		end
	end
end

function LuckService.init()
	PlayerData.loaded:Connect(function(player)
		fortunes[player] = { clock = Luck.new(math.random(0, 2 ^ 31 - 1)), waiting = {} }
	end)
	ProgressService.variantForced:Connect(function(player, variant)
		local fortune = fortunes[player]
		if fortune then
			table.insert(fortune.waiting, variant)
		end
	end)
	PlayerData.released:Connect(function(player)
		fortunes[player] = nil
	end)
end

function LuckService.start()
	RunService.Heartbeat:Connect(step)
end

return LuckService
