--!strict
-- Rebirth.

local Content = require("../content/Content")
local Progress = require("./Progress")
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
function Recore.gain(wallet: Wallet.State): number
	return math.max(0, Recore.shardsFor(wallet.lifetime) - wallet.shards)
end

function Recore.isAvailable(progress: Progress.State): boolean
	return progress.deepest > Content.tuning.recore.layer
end

-- Resets cash, quests and the upgrades that cash buys, and pays the Core Shards. Returns how many. What is kept: Sparks,
-- everything they bought, and every building and tier unlocked. The caller saves the floors as blueprints, clears the
-- plot and locks every floor but the first.
function Recore.apply(wallet: Wallet.State, progress: Progress.State, levels: Upgrades.Levels): number
	assert(Recore.isAvailable(progress), "a Recore isn't available yet")
	local gain = Recore.gain(wallet)
	wallet.shards += gain
	wallet.cash = Content.tuning.startingCash
	wallet.carry = 0
	progress.deepest = 1
	progress.layers = { { quest = 1, sold = 0 } }
	for id in levels do
		if Upgrades.resets(id) then
			levels[id] = 1
		end
	end
	return gain
end

return Recore
