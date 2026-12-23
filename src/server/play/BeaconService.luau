--!strict
-- What the Top Level shows of each player's progress past the last layer: their Star Beacon, which the finale lights
-- and each Recore after it raises a tier, and their Core Drill, which grows with every Recore. Clients draw both (see
-- src/client/world/StarBeacons and CoreTier) from the BeaconTier and Recores attributes on each plot's model. Everyone
-- is told when someone's Beacon lights or grows.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ServerScriptService.Net)
local PlayerData = require(script.Parent.PlayerData)
local PlotService = require(script.Parent.Parent.world.PlotService)
local ProgressService = require(script.Parent.ProgressService)
local RecoreService = require(script.Parent.RecoreService)
local SimService = require(script.Parent.Parent.sim.SimService)
local StarBeacon = require(ReplicatedStorage.Shared.content.StarBeacon)

local BeaconService = {}

local function tierOf(plotIndex: number): number
	local tier = PlotService.model(plotIndex):GetAttribute("BeaconTier")
	return if type(tier) == "number" then tier else 0
end

local function setTier(plotIndex: number, tier: number)
	local level = math.clamp(tier, 0, #StarBeacon)
	PlotService.model(plotIndex):SetAttribute("BeaconTier", if level > 0 then level else nil)
end

local function setRecores(plotIndex: number, recores: number)
	PlotService.model(plotIndex):SetAttribute("Recores", if recores > 0 then recores else nil)
end

local function refresh(player: Player)
	local data, plotIndex = PlayerData.get(player), PlotService.getPlot(player)
	if data and plotIndex then
		setTier(plotIndex, data.progress.beacon)
		setRecores(plotIndex, data.progress.recores)
	end
end

-- Their Beacon is lit, or it may have grown.
local function changed(player: Player, level: number)
	local plotIndex = PlotService.getPlot(player)
	if plotIndex == nil then
		return
	end
	local before = tierOf(plotIndex)
	local now = math.clamp(level, 0, #StarBeacon)
	if now > before then
		-- Before the attribute, so that clients hear what to show before they see it change.
		Net.WorldEvent.fireAll({
			kind = "BeaconLit",
			plot = plotIndex,
			from = before,
			tier = now,
			player = player.DisplayName,
		} :: any)
	end
	setTier(plotIndex, now)
end

-- For measuring in Studio: every plot with a Beacon of a tier and a Core Drill grown by some Recores, owned or not.
function BeaconService.showAll(tier: number, recores: number)
	for plotIndex = 1, #PlotService.models() do
		setTier(plotIndex, tier)
		setRecores(plotIndex, recores)
	end
end

function BeaconService.init()
	PlayerData.loaded:Connect(refresh)
	SimService.plotAdded:Connect(function(_, player)
		refresh(player)
	end)
	ProgressService.beaconChanged:Connect(changed)
	RecoreService.recored:Connect(function(player)
		local data, plotIndex = PlayerData.get(player), PlotService.getPlot(player)
		if data and plotIndex then
			setRecores(plotIndex, data.progress.recores)
		end
	end)
	PlotService.ownerChanged:Connect(function(plotIndex, owner)
		if owner == nil then
			setTier(plotIndex, 0)
			setRecores(plotIndex, 0)
		end
	end)
end

function BeaconService.start() end

return BeaconService
