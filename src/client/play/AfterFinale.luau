--!strict
-- What the quest card shows once every quest there is has been claimed: what a Recore still gives, for as long as it
-- gives anything. Until then PlayerState works out the card.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Recore = require(ReplicatedStorage.Shared.rules.Recore)

-- As Store.RecoreState.
type RecoreState = { count: number, ready: boolean, beacon: number }

-- As the parts of a Store.Order that it sets.
export type Order = {
	titleKey: "sell" | "sellTag" | "have",
	itemId: string,
	progress: number,
	goal: number,
	recore: boolean?,
	recoreFor: ("beacon" | "shards")?,
	shards: number?,
	number: number?,
	total: number?,
}

local AfterFinale = {}

-- Whether every quest there is has been claimed, for a player on quest `quest` of layer `layer`.
function AfterFinale.isFinished(layer: number, quest: number): boolean
	local quests = Content.quests[layer]
	return quests ~= nil and Content.quests[layer + 1] == nil and quest > #quests
end

-- What a Recore is for: a taller Star Beacon, or once that is as tall as it goes, Core Shards. Nil when it would give
-- nothing. `shards` is how many it pays.
function AfterFinale.recoreFor(recore: RecoreState, shards: number): ("beacon" | "shards")?
	if not recore.ready then
		return nil
	elseif Recore.raisesBeacon(recore.beacon) then
		return "beacon"
	end
	return if shards > 0 then "shards" else nil
end

-- What the card shows, or nil when that isn't for here to say, or there is nothing to say. `shards` is what a Recore
-- would pay now. The card keeps the last quest's goal, done.
function AfterFinale.order(layer: number, quest: number, recore: RecoreState, shards: number): Order?
	local after = if AfterFinale.isFinished(layer, quest) then AfterFinale.recoreFor(recore, shards) else nil
	if after == nil then
		return nil
	end
	local total = #Content.quests[layer]
	local goal: any = Content.quests[layer][total].goal
	return {
		titleKey = goal.kind,
		itemId = goal.item or goal.tag or goal.id,
		progress = 1,
		goal = 1,
		recore = true,
		recoreFor = after :: any,
		shards = shards,
		number = total,
		total = total,
	}
end

return AfterFinale
