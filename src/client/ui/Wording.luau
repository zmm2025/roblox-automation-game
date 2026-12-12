--!strict
-- Puts the Store's ids into words.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local FindHint = require(ReplicatedStorage.Shared.rules.FindHint)
local Quests = require(ReplicatedStorage.Shared.content.Quests)
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)

local Wording = {}

-- `levels` has what each level gives, or works it out.
type Upgrade = { name: string, icon: string, levels: { string } | (level: number) -> string }

local function coreBoost(level: number): string
	local permille = Content.upgrades.core_boost[level].salePermille or 1000
	return Text.fill(Strings.shop.tracks.coreBoost, { percent = permille // 10 - 100 })
end

local UPGRADES: { [string]: Upgrade } = {
	pickaxe_power = { name = Strings.shop.pickaxe, icon = "pickaxe", levels = Strings.shop.tracks.pickaxe },
	bigger_bag = { name = Strings.shop.backpack, icon = "backpack", levels = Strings.shop.tracks.backpack },
	belt_speed = { name = Strings.shop.beltSpeed, icon = "belt_speed", levels = Strings.shop.tracks.beltSpeed },
	core_boost = { name = Strings.shop.coreBoost, icon = "core_boost", levels = coreBoost },
	offline_vault = { name = Strings.shop.offlineVault, icon = "clock", levels = Strings.shop.tracks.offlineVault },
}

local function lookUp(section: any, id: string): any
	return section[id] or error(`Strings has no entry for "{id}"`)
end

function Wording.building(id: string): string
	return lookUp(Strings.buildings, id).name
end

function Wording.item(id: string): string
	return lookUp(Strings.items, id).name
end

-- A building with its Mk: "Drill Mk 2".
function Wording.tier(id: string, tier: number): string
	return `{Wording.building(id)} {lookUp(Strings.tiers, tier :: any)}`
end

function Wording.layer(number: number): string
	return Text.fill(Strings.hud.depthGauge.label, { layer = number })
end

-- What a quest's goal asks for: the Store's Order.
type Goal = { titleKey: "sell" | "sellTag", itemId: string, goal: number, [string]: any }

function Wording.orderTitle(order: Goal): string
	if order.titleKey == "sellTag" then
		return Text.fill(Strings.orders.sellTag, { count = order.goal, tag = lookUp(Strings.tags, order.itemId) })
	end
	return Text.fill(Strings.orders.sell, { count = order.goal, item = lookUp(Strings.items, order.itemId).name })
end

-- How to find an item not found yet: "Crack Geodes to find this!"
function Wording.findHint(id: string): string
	local key, machine = FindHint.of(id)
	local template = lookUp(Strings.codex.hints, key)
	return Text.fill(template, { machine = if machine then Wording.building(machine) else "" })
end

-- What an upgrade is called, and its icon.
function Wording.upgrade(id: string): (string, string)
	local upgrade = UPGRADES[id] or error(`Wording has no upgrade called "{id}"`)
	return upgrade.name, upgrade.icon
end

-- What a level of an upgrade gives.
function Wording.upgradeLevel(id: string, level: number): string
	local upgrade = UPGRADES[id]
	local levels = upgrade and upgrade.levels
	if type(levels) == "function" then
		return levels(level)
	end
	return levels and levels[level] or ""
end

-- The key of something a quest unlocks, for Wording.reward.
function Wording.rewardKey(unlock: Quests.Unlock): string
	local entry: any = unlock
	if entry.kind == "breakthrough" then
		return `layer_{entry.layer}`
	elseif entry.kind == "codexLuck" then
		return "codex"
	elseif entry.kind == "tier" then
		return `{entry.id}_mk{entry.tier}`
	elseif entry.kind == "hyperVein" or entry.kind == "recore" or entry.kind == "finale" then
		return entry.kind
	end
	return entry.id
end

-- The icons of the unlocks that aren't buildings or upgrades.
local REWARD_ICONS: { [string]: string } = {
	hyperVein = "meteor",
	recore = "recore",
	finale = "star_beacon",
}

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
	if key == "codex" then
		-- What it really unlocks: the Codex is open from the start, and this turns on its luck.
		return Strings.orders.rewards.codexLuck, "codex"
	elseif UPGRADES[key] then
		return Wording.upgrade(key)
	elseif (Strings.orders.rewards :: any)[key] then
		-- The rest are boosted recipes.
		return lookUp(Strings.orders.rewards, key), REWARD_ICONS[key] or "bolt"
	end
	return Wording.building(key), key
end

return Wording
