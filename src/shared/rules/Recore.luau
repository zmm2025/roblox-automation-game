--!strict
-- Rebirth.

local Content = require("../content/Content")
local Progress = require("./Progress")
local StarBeacon = require("../content/StarBeacon")
local Upgrades = require("./Upgrades")
local Wallet = require("./Wallet")

local Recore = {}

-- The Core Shards that all the cash a player has ever earned is worth.
function Recore.shardsFor(lifetimeCash: number): number
	local tuning = Content.tuning.recore
	local shards = math.floor(tuning.shards * (lifetimeCash / tuning.cash) ^ (1 / 3))
	-- The power can land just under a whole number, so check the next one up.
	return if (shards + 1) ^ 3 * tuning.cash <= lifetimeCash * tuning.shards ^ 3 then shards + 1 else shards
end

-- The Core Shards a Recore would add now: what lifetime cash is worth, less what was paid before.
function Recore.gainOf(lifetimeCash: number, shards: number): number
	return math.max(0, Recore.shardsFor(lifetimeCash) - shards)
end

function Recore.gain(wallet: Wallet.State): number
	return Recore.gainOf(wallet.lifetime, wallet.shards)
end

-- Whether a Recore would raise a Star Beacon at this tier (0 before the finale): not one at the top.
function Recore.raisesBeacon(tier: number): boolean
	return tier > 0 and tier < #StarBeacon
end

function Recore.isAvailable(progress: Progress.State): boolean
	local layer = Content.tuning.recore.layer
	return progress.deepest > layer or Progress.isLayerDone(progress, layer)
end

-- Whether the game has offered the player a Recore yet: it can be done now, or one has been. Until then the HUD and the
-- menus keep quiet about it. `ready` is isAvailable's answer, and `recores` how many they have done.
function Recore.isOffered(ready: boolean, recores: number): boolean
	return ready or recores > 0
end

-- How the Star Beacon looks, or nil before the finale.
function Recore.beacon(progress: Progress.State): StarBeacon.Tier?
	return StarBeacon[progress.beacon]
end

-- Resets cash, quests and the upgrades that cash buys, and pays the Core Shards. Returns how many. What is kept: Sparks,
-- everything they bought, and every building, tier and recipe unlocked. After the finale, it also raises the Star Beacon.
-- The caller saves the floors as blueprints, empties the plot and locks every floor but the first.
function Recore.apply(wallet: Wallet.State, progress: Progress.State, levels: Upgrades.Levels): number
	assert(Recore.isAvailable(progress), "a Recore isn't available yet")
	local gain = Recore.gain(wallet)
	wallet.shards += gain
	wallet.cash = Content.tuning.startingCash
	wallet.carry = 0
	local finished = if Progress.isLayerDone(progress, progress.deepest) then progress.deepest else progress.deepest - 1
	progress.cleared = math.max(progress.cleared, finished)
	progress.deepest = 1
	progress.layers = { { quest = 1, sold = 0 } }
	progress.recores += 1
	if Recore.raisesBeacon(progress.beacon) then
		progress.beacon += 1
	end
	for id in levels do
		if Upgrades.resets(id) then
			levels[id] = 1
		end
	end
	return gain
end

return Recore
