--!strict
-- Puts the Store's ids into words.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)

local Wording = {}

local function lookUp(section: any, id: string): any
	return section[id] or error(`Strings has no entry for "{id}"`)
end

function Wording.building(id: string): string
	return lookUp(Strings.buildings, id).name
end

-- A building with its Mk: "Drill Mk 2".
function Wording.tier(id: string, tier: number): string
	return `{Wording.building(id)} {lookUp(Strings.tiers, tier :: any)}`
end

function Wording.layer(number: number): string
	return Text.fill(Strings.hud.depthGauge.label, { layer = number })
end

function Wording.orderTitle(order: Store.Order): string
	if order.titleKey == "sellTag" then
		return Text.fill(Strings.orders.sellTag, { count = order.goal, tag = lookUp(Strings.tags, order.itemId) })
	end
	return Text.fill(Strings.orders.sell, { count = order.goal, item = lookUp(Strings.items, order.itemId).name })
end

-- What a reward is called, and its icon.
function Wording.reward(key: string): (string, string)
	local layer = string.match(key, "^layer_(%d+)$")
	if layer then
		return Wording.layer(tonumber(layer) :: number), "core"
	end
	local building, tier = string.match(key, "^(.+)_mk(%d+)$")
	if building and tier then
		return `{Wording.building(building)} {lookUp(Strings.tiers, tonumber(tier) :: any)}`, building
	end
	if key == "backpack" then
		return Strings.shop.backpack, "backpack"
	end
	return Wording.building(key), key
end

return Wording
