--!strict
-- Core Quests, and what they unlock.

local Content = require("../content/Content")
local Lookup = require("./Lookup")
local Quests = require("../content/Quests")
local Tracks = require("../content/Upgrades")
local Types = require("../sim/Types")

type Quest = Quests.Quest

-- How far through a layer's quests a player is. `quest` is past the last one when they are all done.
export type Layer = { quest: number, sold: number }

-- Plain data, to be saved as it is.
export type State = {
	-- The deepest layer reached. Only its quests are active.
	deepest: number,
	-- One for each layer reached.
	layers: { Layer },
	buildings: { [string]: boolean },
	-- The highest tier unlocked of each building that has had one.
	tiers: { [string]: number },
	-- The highest level on sale of each upgrade that quests have put on sale.
	tracks: { [string]: number },
	codexLuck: boolean,
	-- The guaranteed Shiny has been given.
	firstShiny: boolean,
}

export type Active = {
	layer: number,
	number: number,
	goal: Quests.Goal,
	unlocks: { Quests.Unlock },
	sold: number,
}

export type Event =
	{ kind: "QuestProgress", layer: number, quest: number, sold: number, count: number }
	-- Give a drill's next item this variant.
	| { kind: "ForceVariant", variant: string }
	| { kind: "QuestComplete", layer: number, quest: number, sparks: number, unlocks: { Quests.Unlock } }
	-- `cash` is the reward for it.
	| { kind: "Breakthrough", layer: number, cash: number }

-- The upgrades that aren't on sale until a quest says so.
local questTracks: { [string]: boolean } = {}
for _, quests in Quests do
	for _, quest in quests do
		for _, unlock in quest.unlocks do
			if unlock.kind == "track" then
				questTracks[unlock.id] = true
			end
		end
	end
end

local Progress = {}

function Progress.new(): State
	return {
		deepest = 1,
		layers = { { quest = 1, sold = 0 } },
		buildings = {},
		tiers = {},
		tracks = {},
		codexLuck = false,
		firstShiny = false,
	}
end

local function questsOf(layer: number): { Quest }
	return Content.quests[layer] or {}
end

-- The quest being worked on, or nil when the deepest layer has none left.
function Progress.active(state: State): Active?
	local layer = state.layers[state.deepest]
	local quest = questsOf(state.deepest)[layer.quest]
	if quest == nil then
		return nil
	end
	return {
		layer = state.deepest,
		number = layer.quest,
		goal = quest.goal,
		unlocks = quest.unlocks,
		sold = layer.sold,
	}
end

-- How full the Core's meter is, from 0 to 1: the share of the deepest layer's quests done. Each one fills the same
-- amount, whatever its size, and the one under way fills its amount as it goes. 0 if the layer has no quests.
function Progress.coreCharge(state: State): number
	local quests = questsOf(state.deepest)
	if #quests == 0 then
		return 0
	end
	local active = Progress.active(state)
	if active == nil then
		return 1
	end
	return (active.number - 1 + active.sold / active.goal.count) / #quests
end

-- Whether a building, at a tier, may be placed or upgraded to.
function Progress.isUnlocked(state: State, typeId: string, tier: number?): boolean
	local def = Lookup.buildings[typeId]
	if def == nil or not state.buildings[typeId] then
		return false
	end
	return (tier or 1) <= (state.tiers[def.tiersWith or typeId] or 1)
end

-- Whether a level of an upgrade is on sale.
function Progress.isOnSale(state: State, trackId: string, level: number): boolean
	return not questTracks[trackId] or level <= (state.tracks[trackId] or 1)
end

-- Whether rare variants may appear: not before the guaranteed Shiny, so that comes first.
function Progress.variantsOpen(state: State): boolean
	return state.firstShiny
end

-- Whether selling an item counts towards a goal.
function Progress.counts(goal: Quests.Goal, itemId: string): boolean
	if goal.kind == "sell" then
		return itemId == goal.item
	end
	local item = Lookup.items[itemId]
	return item ~= nil and item.tags ~= nil and table.find(item.tags, goal.tag) ~= nil
end

local function unlock(state: State, unlocks: { Quests.Unlock })
	for _, entry in unlocks do
		if entry.kind == "building" then
			state.buildings[entry.id] = true
		elseif entry.kind == "tier" then
			state.tiers[entry.id] = math.max(state.tiers[entry.id] or 1, entry.tier)
		elseif entry.kind == "track" then
			state.tracks[entry.id] = math.max(state.tracks[entry.id] or 1, entry.level or #Tracks[entry.id])
		elseif entry.kind == "codexLuck" then
			state.codexLuck = true
		elseif entry.kind == "breakthrough" then
			state.deepest = entry.layer
			state.layers[entry.layer] = { quest = 1, sold = 0 }
		end
	end
end

-- Counts items sold, by belt or by hand, towards the active quest. What is sold past its end is not carried into the
-- next one, so this completes at most one. An "upgrade" unlock is left to Upgrades.grant.
function Progress.applySales(state: State, soldCounts: Types.Counts): { Event }
	local events: { Event } = {}
	local active = Progress.active(state)
	if active == nil then
		return events
	end
	local goal = active.goal
	local added = 0
	for item, variants in soldCounts do
		if Progress.counts(goal, item) then
			for _, count in variants do
				added += count
			end
		end
	end
	if added == 0 then
		return events
	end

	local layer = state.layers[active.layer]
	layer.sold = math.min(active.sold + added, goal.count)
	table.insert(events, {
		kind = "QuestProgress",
		layer = active.layer,
		quest = active.number,
		sold = layer.sold,
		count = goal.count,
	})

	local first = Content.tuning.firstShiny
	if
		not state.firstShiny
		and active.layer == first.layer
		and active.number == first.quest
		and layer.sold >= first.sold
	then
		state.firstShiny = true
		table.insert(events, { kind = "ForceVariant", variant = first.variant })
	end

	if layer.sold >= goal.count then
		local sparks = Content.tuning.sparks
		local isLast = active.number == #questsOf(active.layer)
		layer.quest += 1
		layer.sold = 0
		unlock(state, active.unlocks)
		table.insert(events, {
			kind = "QuestComplete",
			layer = active.layer,
			quest = active.number,
			sparks = if isLast then sparks.lastQuestOfLayer else sparks.quest,
			unlocks = active.unlocks,
		})
		if state.deepest ~= active.layer then
			local cash = (Content.tuning.breakthroughCash :: { [number]: number })[state.deepest] or 0
			table.insert(events, { kind = "Breakthrough", layer = state.deepest, cash = cash })
		end
	end
	return events
end

-- The Sparks for claiming an item in the Codex, or one of its variants.
function Progress.claimSparks(variantId: string): number
	local sparks = Content.tuning.sparks
	if variantId == Lookup.PLAIN then
		return sparks.firstOfItem
	end
	return (sparks.firstOfVariant :: { [string]: number })[variantId]
end

-- What a Rush Quest pays a plot earning this much a second.
function Progress.rushReward(cashPerSecond: number): { cash: number, sparks: number }
	local tuning = Content.tuning
	return {
		cash = math.floor(cashPerSecond * tuning.rushQuestIncomeSeconds),
		sparks = tuning.sparks.rushQuest,
	}
end

return Progress
