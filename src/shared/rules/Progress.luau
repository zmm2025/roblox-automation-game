--!strict
-- Core Quests, and what they unlock.

local Content = require("../content/Content")
local Lookup = require("./Lookup")
local Quests = require("../content/Quests")
local Round = require("../util/Round")
local Tracks = require("../content/Upgrades")
local Types = require("../sim/Types")

type Quest = Quests.Quest

-- How far through a layer's quests a player is. `quest` is past the last one when they are all done. `sold` is how far
-- the quest's goal has got: how many sold, or for a `have` goal, how many of the building there are. `met` is set when
-- the goal is met and the quest waits for the player to claim it, and left out until then.
export type Layer = { quest: number, sold: number, met: boolean? }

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
	-- The boosted recipes unlocked.
	recipes: { [string]: boolean },
	codexLuck: boolean,
	-- The guaranteed Shiny has been given.
	firstShiny: boolean,
	-- How many times as often as usual Hyper Veins come.
	veinRate: number,
	-- A new player's own meteor has landed.
	miniMeteor: boolean,
	-- How many Recores there have been, and the deepest layer whose quests had all been done before one.
	recores: number,
	cleared: number,
	-- The Star Beacon's tier. 0 before the finale.
	beacon: number,
}

-- What a player has, by what quests unlock. Part of what a State has, and the level of each upgrade.
export type Had = {
	buildings: { [string]: boolean },
	tiers: { [string]: number },
	tracks: { [string]: number },
	recipes: { [string]: boolean },
	upgrades: { [string]: number },
	codexLuck: boolean,
	veinRate: number,
	beacon: number,
}

export type Active = {
	layer: number,
	number: number,
	goal: Quests.Goal,
	-- What finishing the quest would unlock.
	unlocks: { Quests.Unlock },
	sold: number,
	-- Its last goal is met, and it waits for the player to claim it.
	met: boolean,
}

export type Event =
	{ kind: "QuestProgress", layer: number, quest: number, sold: number, count: number }
	-- A quest's goal is met. Nothing more counts until the player claims it.
	| { kind: "QuestMet", layer: number, quest: number }
	-- Give a drill's next item this variant.
	| { kind: "ForceVariant", variant: string }
	| { kind: "QuestComplete", layer: number, quest: number, sparks: number, unlocks: { Quests.Unlock } }
	-- The layer's last quest was claimed, and the player can break through to `layer` whenever they choose.
	| { kind: "BreakthroughReady", layer: number }
	-- The player broke through. `cash` is the reward for it.
	| { kind: "Breakthrough", layer: number, cash: number }
	-- The last quest of all. `sparks` is 0 after the first time.
	| { kind: "Finale", sparks: number, beacon: number }

local Progress = {}

function Progress.new(): State
	return {
		deepest = 1,
		layers = { { quest = 1, sold = 0 } },
		buildings = {},
		tiers = {},
		tracks = {},
		recipes = {},
		codexLuck = false,
		firstShiny = false,
		veinRate = 1,
		miniMeteor = false,
		recores = 0,
		cleared = 0,
		beacon = 0,
	}
end

local function questsOf(layer: number): { Quest }
	return Content.quests[layer] or {}
end

-- A quest's goal, for a player who had cleared the layers down to `cleared` before a Recore. It sells less on those. A
-- `have` goal stays as it is: the plot is built again from its blueprints. Clients use this too, for what they show.
function Progress.goalOf(layer: number, number: number, cleared: number): Quests.Goal
	local goal = questsOf(layer)[number].goal
	if layer <= cleared and goal.kind ~= "have" then
		local smaller = table.clone(goal)
		smaller.count = math.ceil(goal.count * Content.tuning.recore.questPermille / 1000)
		-- A belt-only goal teaches the first Drill. After a Recore the floor is built again with its Forges, which turn
		-- all the ore into bars, so ore carried to the Core counts too.
		smaller.by = nil
		return smaller
	end
	return goal
end

-- A quest's goal for a player as they are now.
function Progress.goal(state: State, layer: number, number: number): Quests.Goal
	return Progress.goalOf(layer, number, state.cleared)
end

-- Whether a layer's quests are all done.
function Progress.isLayerDone(state: State, layer: number): boolean
	local reached = state.layers[layer]
	return reached ~= nil and reached.quest > #questsOf(layer)
end

-- What a quest unlocks for a player who has done this many Recores. A layer that needs more of them doesn't open, and the
-- quest offers the Recore instead. Clients use this too, for what they show.
function Progress.unlocksOf(quest: Quest, recores: number): { Quests.Unlock }
	local shut = false
	for _, entry in quest.unlocks do
		if entry.kind == "breakthrough" and (Content.tuning.recore.needed[entry.layer] or 0) > recores then
			shut = true
		end
	end
	local list: { Quests.Unlock } = {}
	for _, entry in quest.unlocks do
		local isOther = if shut then entry.kind == "breakthrough" else entry.kind == "recore"
		if not isOther then
			table.insert(list, entry)
		end
	end
	return list
end

-- Whether a player doesn't have something a quest unlocks. A Recore keeps most of it, and those quests come again. The
-- layer under the one being worked on is always new, as a Recore shuts it, and so is the Recore that opens one.
local function isNew(entry: Quests.Unlock, had: Had): boolean
	if entry.kind == "building" then
		return not had.buildings[entry.id]
	elseif entry.kind == "tier" then
		return entry.tier > (had.tiers[entry.id] or 1)
	elseif entry.kind == "track" then
		return entry.level > (had.tracks[entry.id] or 1)
	elseif entry.kind == "upgrade" then
		return entry.level > (had.upgrades[entry.id] or 1)
	elseif entry.kind == "recipe" then
		return not had.recipes[entry.id]
	elseif entry.kind == "codexLuck" then
		return not had.codexLuck
	elseif entry.kind == "hyperVein" then
		return entry.rate > had.veinRate
	elseif entry.kind == "finale" then
		return had.beacon == 0
	end
	return true
end

-- What a quest unlocks that the player doesn't have yet: what to say it unlocks. When it is nothing, the quest gives only
-- its Sparks. Clients use this for what they show.
function Progress.newUnlocks(quest: Quest, recores: number, had: Had): { Quests.Unlock }
	local list: { Quests.Unlock } = {}
	for _, entry in Progress.unlocksOf(quest, recores) do
		if isNew(entry, had) then
			table.insert(list, entry)
		end
	end
	return list
end

-- The Sparks a quest pays.
function Progress.sparksOf(layer: number, number: number): number
	local sparks = Content.tuning.sparks
	return if number == #questsOf(layer) then sparks.lastQuestOfLayer else sparks.quest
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
		goal = Progress.goal(state, state.deepest, layer.quest),
		unlocks = Progress.unlocksOf(quest, state.recores),
		sold = layer.sold,
		met = layer.met == true,
	}
end

-- The layer the player can break through to now, or nil. It is ready once the deepest layer's last quest is claimed,
-- and stays ready until they choose to go. A layer that needs a Recore first never is.
function Progress.readyLayer(state: State): number?
	if not Progress.isLayerDone(state, state.deepest) then
		return nil
	end
	local last = questsOf(state.deepest)[#questsOf(state.deepest)]
	if last == nil then
		return nil
	end
	for _, entry in Progress.unlocksOf(last, state.recores) do
		if entry.kind == "breakthrough" then
			return entry.layer
		end
	end
	return nil
end

-- How full the Core's meter is, from 0 to 1: the share of the deepest layer's quests done. Each one fills the same
-- amount, whatever its size, and the one under way fills its amount as its goal goes. 0 if the layer has no quests.
function Progress.coreCharge(state: State): number
	local quests = questsOf(state.deepest)
	if #quests == 0 then
		return 0
	end
	local active = Progress.active(state)
	if active == nil then
		return 1
	end
	return (active.number - 1 + math.min(active.sold / active.goal.count, 1)) / #quests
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
	local stats = Tracks[trackId][level]
	return stats ~= nil and (not stats.locked or level <= (state.tracks[trackId] or 1))
end

-- The commands that let a plot's machines use the recipes unlocked. For a plot that has just been made.
function Progress.recipeCommands(state: State): { Types.Command }
	local commands: { Types.Command } = {}
	for _, recipe in Content.recipes do
		if state.recipes[recipe.id] then
			table.insert(commands, { kind = "UnlockRecipe", recipeId = recipe.id })
		end
	end
	return commands
end

-- Whether rare variants may appear: not before the guaranteed Shiny, so that comes first.
function Progress.variantsOpen(state: State): boolean
	return state.firstShiny
end

-- Whether selling an item counts towards a goal. Nothing sold counts towards a `have` goal. With `byHand`, the player
-- carried it to the seller, which a goal for what a belt brings doesn't count.
function Progress.counts(goal: Quests.Goal, itemId: string, byHand: boolean?): boolean
	if goal.kind == "sell" then
		return itemId == goal.item and not (byHand and goal.by == "belt")
	elseif goal.kind == "have" then
		return false
	end
	local item = Lookup.items[itemId]
	return item ~= nil and item.tags ~= nil and table.find(item.tags, goal.tag) ~= nil
end

-- What a building on the plot is, for a `have` goal: its type and tier.
export type Standing = { typeId: string, tier: number }

-- How many of some buildings count towards a `have` goal: those of its type, at its tier or higher. 0 for any other
-- kind of goal.
function Progress.countHave(goal: Quests.Goal, buildings: { Standing }): number
	if goal.kind ~= "have" then
		return 0
	end
	local count = 0
	for _, building in buildings do
		if building.typeId == goal.id and building.tier >= (goal.tier or 1) then
			count += 1
		end
	end
	return count
end

-- What the active quest's goal is, if it is a `have` goal, or nil: what the plot is checked for.
function Progress.haveGoal(state: State): Quests.Goal?
	local active = Progress.active(state)
	return if active and active.goal.kind == "have" then active.goal else nil
end

-- Gives what a quest unlocks. A breakthrough waits for the player: see Progress.breakThrough.
local function unlock(state: State, unlocks: { Quests.Unlock })
	for _, entry in unlocks do
		if entry.kind == "building" then
			state.buildings[entry.id] = true
		elseif entry.kind == "tier" then
			state.tiers[entry.id] = math.max(state.tiers[entry.id] or 1, entry.tier)
		elseif entry.kind == "track" then
			state.tracks[entry.id] = math.max(state.tracks[entry.id] or 1, entry.level)
		elseif entry.kind == "recipe" then
			state.recipes[entry.id] = true
		elseif entry.kind == "hyperVein" then
			state.veinRate = math.max(state.veinRate, entry.rate)
		elseif entry.kind == "finale" then
			state.beacon = math.max(state.beacon, 1)
		elseif entry.kind == "codexLuck" then
			state.codexLuck = true
		end
	end
end

-- Counts items sold towards the active quest's goal. `byHand` says the player carried them to the seller, rather than a
-- belt bringing them. What is sold past the goal is not carried into the next quest. Meeting the goal only marks the
-- quest met: nothing more counts until Progress.claim, so the next quest starts counting at the claim.
function Progress.applySales(state: State, soldCounts: Types.Counts, byHand: boolean?): { Event }
	local events: { Event } = {}
	local active = Progress.active(state)
	if active == nil or active.met then
		return events
	end
	local goal = active.goal
	local added = 0
	for item, variants in soldCounts do
		if Progress.counts(goal, item, byHand) then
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
		layer.met = true
		table.insert(events, { kind = "QuestMet", layer = active.layer, quest = active.number })
	end
	return events
end

-- Sets how many of the building a `have` goal asks for the plot has now. The count can go down as well as up, and a
-- quest met this way is no longer met if it goes back under, until it is claimed. Does nothing for any other goal.
function Progress.applyHave(state: State, count: number): { Event }
	local events: { Event } = {}
	local active = Progress.active(state)
	if active == nil or active.goal.kind ~= "have" then
		return events
	end
	local goal = active.goal
	local layer = state.layers[active.layer]
	local now = math.min(count, goal.count)
	if now == active.sold then
		return events
	end
	layer.sold = now
	table.insert(events, {
		kind = "QuestProgress",
		layer = active.layer,
		quest = active.number,
		sold = now,
		count = goal.count,
	})
	if now >= goal.count and not active.met then
		layer.met = true
		table.insert(events, { kind = "QuestMet", layer = active.layer, quest = active.number })
	elseif now < goal.count and active.met then
		layer.met = nil
	end
	return events
end

-- Claims the active quest once it is met: gives what it unlocks and starts the next one. After a layer's last quest, the
-- next layer is ready, but nothing moves until Progress.breakThrough. Returns nothing when there is no met quest, so a
-- claim that comes too soon, or twice, does nothing. An "upgrade" unlock is left to Upgrades.grant, and a "recipe" one
-- to the simulation's UnlockRecipe.
function Progress.claim(state: State): { Event }
	local events: { Event } = {}
	local active = Progress.active(state)
	if active == nil or not active.met then
		return events
	end
	local sparks = Content.tuning.sparks
	local hadBeacon = state.beacon > 0
	local layer = state.layers[active.layer]
	layer.quest += 1
	layer.sold = 0
	layer.met = nil
	unlock(state, active.unlocks)
	table.insert(events, {
		kind = "QuestComplete",
		layer = active.layer,
		quest = active.number,
		sparks = Progress.sparksOf(active.layer, active.number),
		unlocks = active.unlocks,
	})
	local ready = Progress.readyLayer(state)
	if ready then
		table.insert(events, { kind = "BreakthroughReady", layer = ready })
	end
	for _, entry in active.unlocks do
		if entry.kind == "finale" then
			table.insert(events, {
				kind = "Finale",
				sparks = if hadBeacon then 0 else sparks.finale,
				beacon = state.beacon,
			})
		end
	end
	return events
end

-- Opens the ready layer, when the player chooses to go: it becomes the deepest, with its first quest under way. Returns
-- nothing when no layer is ready.
function Progress.breakThrough(state: State): { Event }
	local ready = Progress.readyLayer(state)
	if ready == nil then
		return {}
	end
	state.deepest = ready
	state.layers[ready] = { quest = 1, sold = 0 }
	local cash = (Content.tuning.breakthroughCash :: { [number]: number })[ready] or 0
	return { { kind = "Breakthrough", layer = ready, cash = cash } }
end

-- Fits progress saved when layers had other quests to the ones there are now, which may be more or fewer. `lengths[layer]`
-- is how many quests each layer had then. A layer whose quests were all done stays done; otherwise the player stays on
-- the same quest number, or the layer's last if it has fewer now, with its goal started again. Nothing unlocked is taken away, and
-- whatever the quests before that number unlock now is given too. Returns the "upgrade" unlocks among those, which are
-- left to Upgrades.grant.
function Progress.refit(state: State, lengths: { number }): { Quests.Unlock }
	local upgrades: { Quests.Unlock } = {}
	for number, layer in state.layers do
		local quests = questsOf(number)
		local wasDone = layer.quest > (lengths[number] or #quests)
		local fitted = if wasDone then #quests + 1 else math.clamp(layer.quest, 1, math.max(#quests, 1))
		if not wasDone then
			layer.sold = 0
			layer.met = nil
		end
		layer.quest = fitted
		local saved: any = layer
		saved.part = nil
		for index = 1, fitted - 1 do
			local given: { Quests.Unlock } = {}
			for _, entry in quests[index].unlocks do
				if entry.kind == "upgrade" then
					table.insert(upgrades, entry)
				elseif entry.kind ~= "finale" then
					table.insert(given, entry)
				end
			end
			unlock(state, given)
		end
	end
	return upgrades
end

-- The Sparks for claiming an item in the Codex, or one of its variants.
function Progress.claimSparks(variantId: string): number
	local sparks = Content.tuning.sparks
	if variantId == Lookup.PLAIN then
		return sparks.firstOfItem
	end
	return (sparks.firstOfVariant :: { [string]: number })[variantId]
end

-- What a Rush Quest pays a plot earning this much a second: from $1,000 up, to two significant figures like a price,
-- rounded down so rounding never adds to it.
function Progress.rushReward(cashPerSecond: number): { cash: number, sparks: number }
	local tuning = Content.tuning
	return {
		cash = Round.down(math.floor(cashPerSecond * tuning.rushQuestIncomeSeconds)),
		sparks = tuning.sparks.rushQuest,
	}
end

return Progress
