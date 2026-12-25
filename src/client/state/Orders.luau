--!strict
-- What the Core Quest card shows, from what the server says of the player's progress.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Rules = require(ReplicatedStorage.Shared.rules.Progress)
local Wording = require("../ui/Wording")

-- `count` is how many the quest's goal needs now (less after a Recore). `met` is a quest waiting to be claimed, and
-- `ready` the layer waiting to be broken through to, or 0.
export type Progress = {
	layer: number,
	quest: number,
	sold: number,
	count: number,
	coreCharge: number,
	met: boolean,
	ready: number,
}

export type Order = {
	-- What kind of goal it is, which says how to word it: "sell", "sellTag" or "have".
	titleKey: "sell" | "sellTag" | "have",
	-- The item to sell, the tag for "sellTag", or the building for "have". Its icon is the card's.
	itemId: string,
	progress: number,
	goal: number,
	-- Only what a belt brings to the Core Drill counts, not what the player carries there.
	by: "belt"?,
	-- The Level that buildings must be at, for a "have" goal.
	tier: number?,
	-- What it unlocks that the player doesn't have: a building id, a building and tier ("drill_mk2"), or a layer
	-- ("layer_2"). See Wording.rewardKey. Nil when that is nothing.
	rewardKey: string?,
	-- Everything it unlocks, the same way, `rewardKey` first.
	rewardKeys: { string }?,
	-- The Sparks it pays, which the card says when it unlocks nothing new.
	sparks: number?,
	-- Its target is met, and it waits for the player to claim it.
	claimable: boolean?,
	-- The layer's quests are all claimed, and the next layer, `nextLayer`, waits for the player to break through.
	ready: boolean?,
	nextLayer: number?,
	-- The layer's quests are all claimed, but `nextLayer` stays shut until the player Recores: the card says so.
	recore: boolean?,
	-- With `recore` after the finale, when there is no next layer: what the Recore is for, and the Core Shards it pays.
	recoreFor: ("beacon" | "shards")?,
	shards: number?,
	-- Which of the layer's quests this is, and how many the layer has.
	number: number?,
	total: number?,
}

local Orders = {}

-- Whether a layer, once its quests are all claimed, still needs a Recore before the one under it opens.
function Orders.needsRecore(layer: number, recores: number): boolean
	return Content.quests[layer + 1] ~= nil and (Content.tuning.recore.needed[layer + 1] or 0) > recores
end

-- `had` is what the player has already: see Had.
function Orders.of(state: Progress, recores: number, had: Rules.Had): Order?
	local quests = Content.quests[state.layer]
	local quest = quests and quests[state.quest]
	local total = if quests then #quests else 0
	local shut = quest == nil
		and state.ready == 0
		and quests ~= nil
		and state.quest > total
		and Orders.needsRecore(state.layer, recores)
	if quest == nil and (state.ready > 0 or shut) and quests then
		-- Every quest is claimed, and the card offers the way down: or, while the layer under stays shut, the Recore
		-- that opens it. It keeps the last quest's goal, done.
		local last = quests[#quests]
		local goal: any = last.goal
		return {
			titleKey = goal.kind,
			itemId = goal.item or goal.tag or goal.id,
			progress = 1,
			goal = 1,
			ready = not shut,
			recore = shut,
			nextLayer = if shut then state.layer + 1 else state.ready,
			number = total,
			total = total,
		}
	elseif quest == nil then
		return nil
	end
	local goal: any = quest.goal
	local said: { any } = Rules.newUnlocks(quest, recores, had)
	local headline = said[1]
	local keys = {}
	for _, unlock in said do
		table.insert(keys, Wording.rewardKey(unlock))
	end
	return {
		titleKey = goal.kind,
		itemId = goal.item or goal.tag or goal.id,
		progress = state.sold,
		-- The server's count is right after a Recore.
		goal = if state.count > 0 then state.count else goal.count,
		-- After a Recore the server counts any sale for a belt-only goal: see Progress.goal.
		by = if state.count > 0 and state.count ~= goal.count then nil else goal.by,
		tier = goal.tier,
		rewardKey = if headline then Wording.rewardKey(headline) else nil,
		rewardKeys = keys,
		sparks = Rules.sparksOf(state.layer, state.quest),
		claimable = state.met,
		number = state.quest,
		total = total,
	}
end

return Orders
