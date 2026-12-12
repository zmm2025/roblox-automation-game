--!strict
-- The upgrades bought for a plot: Pickaxe Power, Bigger Bag, Belt Speed, Core Boost and the Offline Vault.

local Lookup = require("./Lookup")
local Progress = require("./Progress")
local Quests = require("../content/Quests")
local Tracks = require("../content/Upgrades")
local Types = require("../sim/Types")

export type Level = Tracks.Level
export type Price = Tracks.Price

-- The level of each upgrade. Plain data, to be saved as it is.
export type Levels = { [string]: number }

-- How much a player has of each currency.
export type Funds = { cash: number, sparks: number }

-- The building whose tier Belt Speed raises, along with everything that shares it.
local BELT = "belt"

local Upgrades = {}

-- The most levels one press of Max buys.
Upgrades.MOST_AT_ONCE = 500

function Upgrades.new(): Levels
	local levels: Levels = {}
	for id in Tracks do
		levels[id] = 1
	end
	return levels
end

-- What an upgrade gives now.
function Upgrades.current(levels: Levels, id: string): Level
	local track = Tracks[id]
	assert(track, `there is no upgrade called {id}`)
	return track[levels[id] or 1]
end

-- The next level, or nil at the top. Without a price, it comes from a quest.
function Upgrades.next(levels: Levels, id: string): Level?
	return Tracks[id][(levels[id] or 1) + 1]
end

-- What the next level costs. Nil if it can't be bought with anything.
function Upgrades.price(levels: Levels, id: string): Price?
	local track = Tracks[id]
	if track == nil then
		return nil
	end
	local level = track[(levels[id] or 1) + 1]
	return level and level.price
end

-- Whether the next level is on sale, at any price.
function Upgrades.isOnSale(levels: Levels, id: string, progress: Progress.State): boolean
	return Upgrades.price(levels, id) ~= nil and Progress.isOnSale(progress, id, (levels[id] or 1) + 1)
end

-- Whether the next level can be bought.
function Upgrades.canBuy(levels: Levels, id: string, funds: Funds, progress: Progress.State): boolean
	local price = Upgrades.price(levels, id)
	if price == nil or not Upgrades.isOnSale(levels, id, progress) then
		return false
	end
	return price.amount <= (if price.currency == "cash" then funds.cash else funds.sparks)
end

-- What buying as many levels as can be paid for would do, one after another at their own prices, up to `most`: how
-- many levels, and what they cost in all, in the next level's currency. 0 levels when not even the next can be bought.
function Upgrades.maxBuy(
	levels: Levels,
	id: string,
	funds: Funds,
	progress: Progress.State,
	most: number
): (number, number, string?)
	local trial: Levels = table.clone(levels)
	local left: Funds = { cash = funds.cash, sparks = funds.sparks }
	local count, total = 0, 0
	local first = Upgrades.price(levels, id)
	while count < most and Upgrades.canBuy(trial, id, left, progress) do
		local price = Upgrades.price(trial, id) :: Price
		if first and price.currency ~= first.currency then
			break
		end
		if price.currency == "cash" then
			left.cash -= price.amount
		else
			left.sparks -= price.amount
		end
		total += price.amount
		count += 1
		Upgrades.raise(trial, id)
	end
	return count, total, if first then first.currency else nil
end

-- Goes up a level. Paying for it is up to the caller.
function Upgrades.raise(levels: Levels, id: string)
	assert(Upgrades.next(levels, id), `{id} has no next level`)
	levels[id] = (levels[id] or 1) + 1
end

-- Gives what a quest unlocks, if it is an upgrade. Never lowers one.
function Upgrades.grant(levels: Levels, unlock: Quests.Unlock)
	if unlock.kind == "upgrade" then
		levels[unlock.id] = math.max(levels[unlock.id] or 1, unlock.level)
	end
end

-- Whether a Recore takes an upgrade back: one that cash buys.
function Upgrades.resets(id: string): boolean
	for _, level in Tracks[id] do
		if level.price and level.price.currency == "cash" then
			return true
		end
	end
	return false
end

function Upgrades.orePerHit(levels: Levels): number
	return Upgrades.current(levels, "pickaxe_power").orePerHit :: number
end

function Upgrades.slots(levels: Levels): number
	return Upgrades.current(levels, "bigger_bag").slots :: number
end

-- What everything the plot sells is multiplied by, in permille: Core Boost.
function Upgrades.salePermille(levels: Levels): number
	return Upgrades.current(levels, "core_boost").salePermille :: number
end

-- Whether Belt Speed sets a building's tier: belts, and what shares their tiers.
function Upgrades.isLane(typeId: string): boolean
	local def = Lookup.buildings[typeId]
	return def ~= nil and (def.tiersWith or typeId) == BELT
end

-- The tier to place a building at. Anything that isn't a lane starts at 1 and is upgraded one by one.
function Upgrades.placeTier(levels: Levels, typeId: string): number
	return if Upgrades.isLane(typeId) then Upgrades.current(levels, "belt_speed").beltTier :: number else 1
end

-- The commands that bring a plot's lanes up to Belt Speed's tier. Apply them after buying a level of it.
function Upgrades.beltCommands(levels: Levels, buildings: { Types.BuildingInfo }): { Types.Command }
	local commands: { Types.Command } = {}
	for _, building in buildings do
		local tier = Upgrades.placeTier(levels, building.typeId)
		if building.tier < tier then
			table.insert(commands, { kind = "SetTier", id = building.id, tier = tier })
		end
	end
	return commands
end

-- The share of the offline rate that is paid, in permille, and the most hours it is paid for.
function Upgrades.vault(levels: Levels): (number, number)
	local level = Upgrades.current(levels, "offline_vault")
	return level.offlineRatePermille :: number, level.offlineCapHours :: number
end

return Upgrades
