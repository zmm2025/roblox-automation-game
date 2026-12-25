--!strict
-- What the player has, by what quests unlock, for the rules that say what is new to them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Progress = require(ReplicatedStorage.Shared.rules.Progress)
local Store = require("./Store")

return function(): Progress.Had
	local unlocks = Store.unlocks()
	return {
		buildings = unlocks,
		tiers = Store.tiers(),
		tracks = Store.tracks(),
		recipes = Store.recipes(),
		upgrades = Store.upgrades(),
		codexLuck = unlocks.codexLuck == true,
		veinRate = Store.veinRate(),
		beacon = Store.recore().beacon,
	}
end
