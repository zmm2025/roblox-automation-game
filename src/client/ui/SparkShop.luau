--!strict
-- What Sparks are for: the Shop's upgrades priced in Sparks. The Sparks counter opens the Shop at them, says when they
-- go on sale if none is yet, and the first time the player can pay for one a tip says so (see Tips).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Tips = require("../state/Tips")
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local Vide = require(ReplicatedStorage.Packages.Vide)

local SparkShop = {}

-- What rules/Upgrades asks of a player's progress.
local function progress(): any
	return { tracks = Store.tracks() }
end

-- The upgrades whose next level costs Sparks.
function SparkShop.ids(): { string }
	local found = {}
	local levels = Store.upgrades()
	for id in Upgrades.new() do
		local price = Upgrades.price(levels, id)
		if price and price.currency == "sparks" then
			table.insert(found, id)
		end
	end
	table.sort(found)
	return found
end

-- Whether anything priced in Sparks is on sale now.
function SparkShop.onSale(): boolean
	for _, id in SparkShop.ids() do
		if Upgrades.isOnSale(Store.upgrades(), id, progress()) then
			return true
		end
	end
	return false
end

-- Whether the player can pay for something priced in Sparks now.
function SparkShop.affordable(): boolean
	local funds = { cash = Store.cash(), sparks = Store.sparks() }
	for _, id in SparkShop.ids() do
		if Upgrades.canBuy(Store.upgrades(), id, funds, progress()) then
			return true
		end
	end
	return false
end

-- What the Sparks counter's tooltip says: what Sparks buy, or which quest puts the first of it on sale.
function SparkShop.tooltip(): string
	local words = Strings.sparks
	if SparkShop.onSale() then
		return words.spend
	end
	local ids = SparkShop.ids()
	for layer, quests in Content.quests do
		for number, quest in quests do
			for _, unlock in quest.unlocks :: { any } do
				if (unlock.kind == "track" or unlock.kind == "upgrade") and table.find(ids, unlock.id) then
					return Text.fill(words.locked, { layer = layer, quest = number })
				end
			end
		end
	end
	return words.spend
end

-- Opens the Shop at what Sparks buy.
function SparkShop.open()
	Store.openShopAt("sparks")
end

-- Says once, as a tip, when the player can first pay for something with Sparks.
local said = false
function SparkShop.watch()
	Vide.effect(function()
		if not said and SparkShop.affordable() then
			said = true
			Vide.untrack(function()
				Tips.show("spend_sparks")
				return nil
			end)
		end
	end)
end

return SparkShop
