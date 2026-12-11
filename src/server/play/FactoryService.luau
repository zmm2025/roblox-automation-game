--!strict
-- Puts a player's factory back when they return, and keeps it in their data.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ServerScriptService.Net)
local PlayerData = require(script.Parent.PlayerData)
local PlotService = require(script.Parent.Parent.world.PlotService)
local Prices = require(ReplicatedStorage.Shared.rules.Prices)
local Progress = require(ReplicatedStorage.Shared.rules.Progress)
local SavedLayout = require(ReplicatedStorage.Shared.rules.SavedLayout)
local SimService = require(script.Parent.Parent.sim.SimService)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Wallet = require(ReplicatedStorage.Shared.rules.Wallet)

local FactoryService = {}

-- Players whose factory is back. What is on anyone else's plot must never be saved over the factory they had.
local restored: { [Player]: true } = {}

-- Pays back what buildings cost. `layout` is everything, counting them.
local function refund(
	player: Player,
	data: PlayerData.Data,
	layout: { Types.LayoutBuilding },
	buildings: { Types.LayoutBuilding }
)
	local owned = Prices.count(layout)
	local total = 0
	for _, building in buildings do
		local ok, price = pcall(Prices.refundAll, { building :: Prices.Building }, owned)
		if ok then
			total += price
			Prices.adjust(owned, building, -1)
		else
			-- SaveShape's migrations should have seen to it.
			warn(`[Deepbelt] no price to pay back {player.UserId}'s {building.typeId} on floor {building.floor}`)
		end
	end
	Wallet.giveBack(data.wallet, total)
	Net.FactoryRefund.fire(player, { count = #buildings, cash = total })
end

-- Does nothing until both their data and their plot are here.
local function restore(player: Player)
	local data, plotIndex = PlayerData.get(player), PlotService.getPlot(player)
	if restored[player] or data == nil or plotIndex == nil or not SimService.hasPlot(plotIndex) then
		return
	end
	restored[player] = true
	PlotService.unlockFloor(plotIndex, data.progress.deepest, true)
	for _, command in Progress.recipeCommands(data.progress) do
		SimService.issue(plotIndex, command)
	end
	local layout = SavedLayout.unpack(data.factory)
	local refused = SimService.place(plotIndex, layout)
	if #refused > 0 then
		refund(player, data, layout, refused)
	end
end

function FactoryService.init()
	PlayerData.loaded:Connect(restore)
	SimService.plotAdded:Connect(function(_, player)
		restore(player)
	end)
	PlayerData.saving:Connect(function(player, data)
		local plotIndex = PlotService.getPlot(player)
		if restored[player] and plotIndex then
			data.factory = SavedLayout.pack(SimService.layout(plotIndex))
		end
	end)
	-- Only now, so that their factory is still there to be saved.
	PlayerData.released:Connect(function(player)
		restored[player] = nil
		PlotService.release(player)
	end)
end

function FactoryService.start() end

return FactoryService
