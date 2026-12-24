--!strict
-- What the quest card shows, from what the server says of the player's progress. PlayerState puts it in the Store.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Recore = require(ReplicatedStorage.Shared.rules.Recore)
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

-- As Store.RecoreState. The Store itself can't be loaded by the tests.
export type RecoreState = { count: number, ready: boolean, beacon: number }

local QuestCard = {}

-- A quest's unlocks that are said. A Recore is only offered while the layer after it stays shut.
function QuestCard.saidOf(layer: number, unlocks: { any }, recores: number): { any }
	local said = {}
	for _, unlock in unlocks do
		if unlock.kind ~= "recore" or recores < (Content.tuning.recore.needed[layer + 1] or 0) then
			table.insert(said, unlock)
		end
	end
	return said
end

-- Whether a layer, once its quests are all claimed, still needs a Recore before the one under it opens.
function QuestCard.needsRecore(layer: number, recores: number): boolean
	return Content.quests[layer + 1] ~= nil and (Content.tuning.recore.needed[layer + 1] or 0) > recores
end

-- What a Recore after the finale is for, or nil when it would give nothing: a taller Star Beacon, or once that is as
-- tall as it goes, Core Shards. `shards` is how many it pays.
function QuestCard.recoreFor(recore: RecoreState, shards: number): ("beacon" | "shards")?
	if not recore.ready then
		return nil
	elseif Recore.raisesBeacon(recore.beacon) then
		return "beacon"
	end
	return if shards > 0 then "shards" else nil
end

-- Whether every quest there is has been claimed.
function QuestCard.isFinished(state: Progress): boolean
	local quests = Content.quests[state.layer]
	return quests ~= nil and Content.quests[state.layer + 1] == nil and state.quest > #quests
end

-- A Store.Order, or nil when there is nothing to show. `shards` is what a Recore would pay now.
function QuestCard.orderOf(state: Progress, recore: RecoreState, shards: number): any
	local recores = recore.count
	local quests = Content.quests[state.layer]
	local quest = quests and quests[state.quest]
	local total = if quests then #quests else 0
	local shut = quest == nil
		and state.ready == 0
		and quests ~= nil
		and state.quest > total
		and QuestCard.needsRecore(state.layer, recores)
	local after = if QuestCard.isFinished(state) then QuestCard.recoreFor(recore, shards) else nil
	if after then
		-- The finale has been. The card keeps offering what there is still to gain.
		local goal: any = quests[total].goal
		return {
			titleKey = goal.kind,
			itemId = goal.item or goal.tag or goal.id,
			progress = 1,
			goal = 1,
			recore = true,
			recoreFor = after,
			shards = shards,
			number = total,
			total = total,
		}
	end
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
	local said = QuestCard.saidOf(state.layer, quest.unlocks, recores)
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
		claimable = state.met,
		number = state.quest,
		total = total,
	}
end

return QuestCard
