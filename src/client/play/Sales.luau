--!strict
-- Shows the player's sales: what is in their backpack flying into the Core, and what their factory's items fetch.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Cues = require("./Cues")
local Effects = require(script.Parent.Parent.factory.Effects)
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local ItemFlight = require("./ItemFlight")
local Net = require(ReplicatedStorage.Net)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Popups = require("./Popups")
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../ui/Theme")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Sales = {}

local PLAIN = "none"
-- The most items to show flying out of the backpack, and the time from one to the next.
local MOST_ITEMS = 12
local ITEM_SECONDS = 0.045
local FLIGHT_SECONDS = 0.42
-- The most often that one seller's sales are shown.
local POP_SECONDS = 1
local MOST_COINS = 14

-- What each seller has taken in since it last showed it, by about where it is.
type Till = { position: Vector3, cash: number, shownAt: number }

local tills: { [Vector3]: Till } = {}

local function worth(cash: number): string
	return Text.fill(Strings.hud.salePopup, { cash = NumberFormat.cash(cash) })
end

-- Where something that sells takes things in, from its first cell.
local function mouthOf(plotIndex: number, floor: number, x: number, z: number): Vector3
	local core = Content.core
	if x == core.x and z == core.z then
		local mouth = FactoryView.coreMouth(plotIndex, floor)
		if mouth then
			return mouth
		end
	end
	return WorldConfig.cellToWorld(plotIndex, floor, x + 0.5, z + 0.5).Position + Vector3.yAxis * 3
end

local function throwCoins(position: Vector3, count: number)
	local camera = workspace.CurrentCamera
	if camera then
		local point, onScreen = camera:WorldToScreenPoint(position)
		if onScreen then
			Store.throwCoins(Vector2.new(point.X, point.Y), count)
		end
	end
end

local function hearBagSold(message: any)
	local plotIndex = SimClient.localPlot()
	local character = Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	if plotIndex == nil or root == nil then
		return
	end
	local mouth = mouthOf(plotIndex, message.floor, message.x, message.z)
	Cues.play("SellBag", mouth)
	Popups.show(mouth - Vector3.yAxis * 2, worth(message.cash), Theme.colors.gold, 5)

	local total, thrown = 0, 0
	for _, entry in message.items do
		total += entry.count
		for _ = 1, entry.count do
			if thrown < MOST_ITEMS then
				thrown += 1
				task.delay(thrown * ITEM_SECONDS, function()
					if root.Parent then
						local from = (root.CFrame * CFrame.new(0, 0.6, 0.8)).Position
						ItemFlight.throw(
							entry.item,
							from,
							function()
								return mouth
							end,
							FLIGHT_SECONDS,
							4,
							function(at)
								Effects.burst(at, Theme.colors.gold, 7, true)
							end
						)
					end
				end)
			end
		end
	end
	task.delay(FLIGHT_SECONDS, function()
		Effects.ring(mouth, Theme.colors.gold, 12)
		throwCoins(mouth, math.clamp(total, 3, MOST_COINS))
	end)
end

local function hearSold(plotIndex: number, _itemId: string, variantId: string, value: number, position: Vector3)
	if plotIndex ~= SimClient.localPlot() then
		return
	end
	if variantId ~= PLAIN then
		Popups.show(position + Vector3.yAxis * 2, worth(value), Theme.variants[variantId].color, 3.6)
		return
	end
	local place = Vector3.new(position.X // 8, position.Y // 8, position.Z // 8)
	local till = tills[place]
	if till then
		till.cash += value
	else
		tills[place] = { position = position, cash = value, shownAt = 0 }
	end
end

local function showTills()
	local now = os.clock()
	for _, till in tills do
		if till.cash > 0 and now - till.shownAt >= POP_SECONDS then
			Popups.show(till.position + Vector3.yAxis * 2, worth(till.cash), Theme.colors.mint)
			till.cash = 0
			till.shownAt = now
		end
	end
end

function Sales.start()
	Net.BagSold.on(hearBagSold)
	FactoryView.sold:Connect(hearSold)
	RunService.Heartbeat:Connect(showTills)
end

return Sales
