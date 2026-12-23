--!strict
-- Shows the player's sales: what is in their backpack flying into the Core, and what their factory's items fetch.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local CoreGlow = require(script.Parent.Parent.juice.CoreGlow)
local Cues = require("./Cues")
local Effects = require(script.Parent.Parent.factory.Effects)
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local ItemFlight = require("./ItemFlight")
local Net = require(ReplicatedStorage.Net)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Popups = require("./Popups")
local Reveals = require("./Reveals")
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../ui/Theme")
local Tills = require("./Tills")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

local Sales = {}

local PLAIN = "none"
-- The most items to show flying out of the backpack, and the time from one to the next.
local MOST_ITEMS = 12
local ITEM_SECONDS = 0.045
local FLIGHT_SECONDS = 0.42
-- The most often that one seller's sales are shown, and the most numbers in a second from all of them.
local POP_SECONDS = 1
local MOST_POPS = 5
local MOST_COINS = 14
-- How many coins fly to the cash each time that a seller's sales are shown.
local POP_COINS = 3
-- Once a factory is this fast, its coins are left out.
local FAST_SALES = 12
-- How big a rare item's sale shows, in studs and at most of the screen's height, and whether it stays up longer.
local RARE_SALES: { [string]: { studs: number, most: number, long: boolean? } } = {
	shiny = { studs = 3.6, most = 0.07 },
	golden = { studs = 5, most = 0.1 },
	prismatic = { studs = 8, most = 0.16, long = true },
	voidheart = { studs = 10, most = 0.2, long = true },
}

-- By about where each seller is.
local tills = Tills.new(POP_SECONDS, MOST_POPS)
local places: { [Vector3]: Vector3 } = {}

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
		CoreGlow.kick(mouth, 3)
		throwCoins(mouth, math.clamp(total, 3, MOST_COINS))
	end)
end

local function hearSold(plotIndex: number, _itemId: string, variantId: string, value: number, position: Vector3)
	if plotIndex ~= SimClient.localPlot() then
		return
	end
	Cues.play("Sale", position)
	if variantId ~= PLAIN then
		throwCoins(position, MOST_COINS)
		local variant = Lookup.variants[variantId]
		-- It says what it was, so a rare one is told apart from a plain big sale.
		local named = (Strings.variants :: any)[variantId]
		local text = Text.fill(if named then Strings.reveals.saleNamed else Strings.reveals.salePopup, {
			variant = if named then named.name else "",
			cash = NumberFormat.cash(value),
			count = NumberFormat.commas(variant.multiplier),
		})
		local size = RARE_SALES[variantId] or RARE_SALES.shiny
		local big = size.long == true
		Popups.show(position + Vector3.yAxis * 2, text, Theme.variants[variantId].color, size.studs, size.most, big)
		Reveals.sold(variantId, position)
		return
	end
	local place = Vector3.new(position.X // 8, position.Y // 8, position.Z // 8)
	places[place] = position
	Tills.add(tills, place, value)
end

local function showTills()
	for _, pop in Tills.take(tills, os.clock()) do
		local position = places[pop.key]
		Popups.show(position + Vector3.yAxis * 2, worth(pop.cash), Theme.colors.mint, 2.6)
		if pop.sales <= FAST_SALES then
			throwCoins(position, math.min(pop.sales, POP_COINS))
		end
	end
end

function Sales.start()
	Net.BagSold.on(hearBagSold)
	FactoryView.sold:Connect(hearSold)
	RunService.Heartbeat:Connect(FrameProbe.wrap("play.Sales", showTills))
end

return Sales
