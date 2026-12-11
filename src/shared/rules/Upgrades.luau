--!strict
-- The upgrades bought for a plot: Pickaxe Power, Bigger Bag and the Offline Vault.

local Quests = require("../content/Quests")
local Tracks = require("../content/Upgrades")

export type Level = Tracks.Level
export type Price = Tracks.Price

-- The level of each upgrade. Plain data, to be saved as it is.
export type Levels = { [string]: number }

-- How much a player has of each currency.
export type Funds = { cash: number, sparks: number }

local Upgrades = {}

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

-- What the next level costs, if it can be bought.
function Upgrades.price(levels: Levels, id: string): Price?
	local track = Tracks[id]
	if track == nil then
		return nil
	end
	local level = track[(levels[id] or 1) + 1]
	return level and level.price
end

-- Whether the next level can be bought.
function Upgrades.canBuy(levels: Levels, id: string, funds: Funds): boolean
	local price = Upgrades.price(levels, id)
	if price == nil then
		return false
	end
	return price.amount <= (if price.currency == "cash" then funds.cash else funds.sparks)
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

-- The share of the offline rate that is paid, in permille, and the most hours it is paid for.
function Upgrades.vault(levels: Levels): (number, number)
	local level = Upgrades.current(levels, "offline_vault")
	return level.offlineRatePermille :: number, level.offlineCapHours :: number
end

return Upgrades
