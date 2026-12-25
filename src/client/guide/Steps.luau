--!strict
-- The one thing a player must do next for their Core Quest, which the quest card says under the quest and the arrow
-- points at. A quest lists its steps in Quests.luau; the first one that the game doesn't show done yet is the one. It
-- only goes by how things stand now, so doing things out of order skips ahead, and there is nothing to get stuck on.
-- Anything the player might like to do but doesn't have to is never a step: see Tips. No Roblox APIs, so the tests run
-- it under Lune.

-- Whether what comes out of some buildings gets to the Core:
--   - `none`: there are none of them.
--   - `broken`: none of it does, as a belt or a machine is missing.
--   - `clash`: none of it does, and something waits at a machine that can't use it, with everything behind that.
--   - `paused`: it would, but for a machine that the player paused.
--   - `whole`: some does.
export type Line = "none" | "broken" | "clash" | "paused" | "whole"

-- What a quest's goal asks for: see Quests.Goal in the shared content.
export type Goal = { kind: string, id: string?, by: string?, count: number, [string]: any }

-- The name of one of a quest's steps: see Quests.Step.
export type Name = string

export type State = {
	-- What the quest under way asks for, and how many more it needs.
	goal: Goal,
	left: number,
	-- How far it has got.
	progress: number,
	-- What is in the backpack, and how much fits.
	bag: number,
	bagSize: number,
	cash: number,
	-- How long the quest's count has stood still, in seconds.
	idle: number,
	-- What the next one costs on layer 1. Nil when there's nowhere for another, or it isn't unlocked.
	drillPrice: number?,
	forgePrice: number?,
	-- What the next Level of the building to upgrade costs.
	upgradePrice: number?,
	-- The best place for a Forge, if there is one that would do some good: on a belt, or in front of a Drill with none. For
	-- one more Forge than a line has already, only a place that has its bars get to the Core at once counts.
	forgeSpot: ("belt" | "drill")?,
	-- On their own floor 1, which is where layer 1's steps are, and the floor they are standing on.
	isHome: boolean,
	standing: number?,
	isBuilding: boolean,
	-- The part in hand.
	part: string?,
	-- On layer 1: Drills and Forges, ore from the Drills, and bars from the Forges.
	drills: number,
	forges: number,
	ore: Line,
	bars: Line,
	-- Whether any Drill's ore gets to the Core as ore, whether any Forge gets ore, and whether one that gets none has a
	-- way out to the Core.
	raw: boolean,
	fed: boolean,
	joined: boolean,
	-- Whether there is a way for a Belt from a Drill into that one.
	feedable: boolean,
	-- How many Drills have ore that goes nowhere, not even into a Forge.
	loose: number,
	-- Whether there is a way for a Belt from one of those, or it can be turned so that there is.
	joinable: boolean,
	-- The building that a paused line waits for, and what to take off a line that clashes.
	paused: string?,
	clash: string?,
	-- What to turn round before there is a way for a Belt from a loose Drill, and for one from a Forge.
	drillTurn: string?,
	forgeTurn: string?,
	-- Of the building a `have` goal asks for, how many are below its Level, and the floor of the first one of them, or
	-- of the first one there is when none is below it.
	lower: number,
	partFloor: number?,
	-- On the whole plot.
	crafters: number,
	lifts: number,
	generators: number,
	-- The floor that makes what the goal asks for, if it is one above the deepest.
	itemFloor: number?,
}

-- Something in the world to point at: where to mine, the Core, where a drill or a forge goes, where a belt goes from a
-- Drill, from one that is to have a line of its own, and from a Forge, a building to upgrade, a Crafter or a Forge to
-- feed, what is paused, what to take off a line, what to turn round so that a Drill or a Forge has a way out; or for gems, a Geode rock to mine, one for a Drill, where a
-- Geode Cracker goes, the Cracker, or where a belt from the Cracker goes; or where a line stops, or what Mend found.
export type Target =
	"ore"
	| "core"
	| "drillSpot"
	| "forgeSpot"
	| "beltPath"
	| "ownPath"
	| "forgePath"
	| "upgrade"
	| "crafter"
	| "hungryForge"
	| "paused"
	| "clash"
	| "drillTurn"
	| "forgeTurn"
	| "geode"
	| "geodeSpot"
	| "crackerSpot"
	| "cracker"
	| "crackerPath"
	| "broken"
	| "fix"

export type Step = {
	-- What to say: an entry in Strings.tutorial.
	id: string,
	target: Target?,
	-- The part they need in hand, if it isn't yet.
	pick: string?,
	-- The part it is about putting down, in hand or not.
	place: string?,
	-- The building it is about, when that isn't one to pick.
	part: string?,
	-- A part of the HUD to point at. See ui/Anchors.
	anchor: string?,
	-- Where it is, for one that Mend found: the same words for another place are another step.
	at: string?,
}

-- What a step to mine for something goes by.
export type Saving = {
	goal: Goal,
	left: number,
	bag: number,
	bagSize: number,
	isBuilding: boolean,
}

local Steps = {}

-- The layer whose steps are on floor 1, where the Drills, Belts and Forges of the first quests go.
Steps.LAYER = 1
-- How long a goal of so many Drills says nothing after each.
Steps.QUIET_SECONDS = 20
-- The anchor that stands for the Home button, which isn't always there. See Guide.
Steps.HOME = "home"

-- The steps that are on floor 1 of the player's own plot. Upgrading is too, unless what to upgrade is on another floor.
local AT_HOME: { [string]: boolean } = { mine = true, drill = true, belt = true, forge = true, upgrade = true }

-- The building a target is a place for.
local PLACES: { [Target]: string } = {
	drillSpot = "drill",
	forgeSpot = "forge",
	beltPath = "belt",
	ownPath = "belt",
	forgePath = "belt",
	hungryForge = "belt",
	geodeSpot = "drill",
	crackerSpot = "cracker",
	crackerPath = "belt",
}

local function step(id: string, target: Target?): Step
	return { id = id, target = target, pick = nil, place = nil, part = nil, anchor = nil }
end

-- The building a step is about putting down, if it is about one.
function Steps.partOf(made: Step): string?
	return made.place or made.pick or (if made.target then PLACES[made.target] else nil)
end

-- Building something, after getting it in hand.
local function build(state: State, id: string, part: string, target: Target?): Step
	local made = step(id, target)
	if state.part ~= part then
		made.pick = part
	end
	made.place = part
	made.part = part
	return made
end

-- Getting some ore to sell. `id` is what it's for.
local function mine(state: Saving, id: string): Step
	if state.isBuilding then
		-- Not while they are building something, which they may well be doing on purpose.
		local made = step("leave_build")
		made.anchor = "done"
		return made
	end
	local isFull = state.bag >= state.bagSize
	local isEnough = state.goal.kind == "sell" and state.goal.by == nil and state.bag >= state.left
	if state.bag > 0 and (isFull or isEnough) then
		return step("first_sale", "core")
	end
	return step(id, "ore")
end

-- Mining for a part that Mend asks for.
function Steps.save(state: Saving, id: string): Step
	return mine(state, id)
end

-- A Drill on a free rock, or the ore to pay for it.
local function placeDrill(state: State): Step
	if state.drillPrice and state.cash < state.drillPrice then
		return mine(state, "save_drill")
	end
	return build(state, "place_drill", "drill", "drillSpot")
end

-- What holds a line up although the line is all there: a paused machine, or something that isn't to be on it. Nil when a
-- line isn't.
local function stalled(state: State, line: Line): Step?
	if line ~= "paused" and line ~= "clash" then
		return nil
	end
	local made = if line == "paused" then step("resume_part", "paused") else step("clash_part", "clash")
	made.part = if line == "paused" then state.paused else state.clash
	return made
end

-- Turning something round.
local function turn(part: string, target: Target): Step
	local made = step("turn_part", target)
	made.part = part
	return made
end

-- A Belt from a Drill, to the Core or as `target` says, or first a way out for it.
local function joinDrill(state: State, target: Target): Step
	if state.drillTurn then
		return turn(state.drillTurn, "drillTurn")
	end
	return build(state, "draw_belt", "belt", target)
end

-- A Belt from a Forge to the Core, or first a way out for it.
local function joinForge(state: State): Step
	if state.forgeTurn then
		return turn(state.forgeTurn, "forgeTurn")
	end
	return build(state, "join_forge", "belt", "forgePath")
end

-- The building a `have` goal asks for, if the goal is one.
local function haveOf(goal: Goal): string?
	return if goal.kind == "have" then goal.id else nil
end

-- Back to where the step is: from another floor of their own by layer 1's button, and from anywhere else by the Home
-- button, whichever floor the step is on, as a layer's button does nothing for someone who stands at that depth. `standing` is the floor of their own that they are on, if any. The arrow is for when that button isn't there.
function Steps.goHome(standing: number?): Step
	local made = step("go_home", "core")
	made.anchor = if standing then `floor{Steps.LAYER}` else Steps.HOME
	return made
end

-- After a Recore, the button that puts a floor back as it was, in place of doing it by hand: see build/RebuildHint.
function Steps.rebuild(): Step
	return step("rebuild_layer")
end

-- Whether a step has the player place or upgrade something, and not save up for it.
function Steps.isByHand(made: Step?): boolean
	return made ~= nil and (made.place ~= nil or made.id == "upgrade_part")
end

-- What a step asks for now, and whether the game shows it done. A step that is never done is the last thing to do: the
-- quest goes on from there by itself.
function Steps.evaluate(name: Name, state: State): (Step?, boolean)
	local goal = state.goal
	if name == "mine" then
		return mine(state, "mine_ore"), false
	elseif name == "drill" then
		if state.drills > 0 then
			-- A goal of so many: the player goes at their own pace, and is only asked for the next when none has come for a while.
			local wantsMore = haveOf(goal) == "drill" and state.left > 0 and state.drillPrice ~= nil
			if not wantsMore or state.idle < Steps.QUIET_SECONDS then
				return nil, true
			end
		end
		return placeDrill(state), false
	elseif name == "join" then
		if state.loose == 0 or not state.joinable then
			return nil, true
		end
		-- By a way of its own where there is one: a second Forge has to go on it next.
		return joinDrill(state, "ownPath"), false
	elseif name == "belt" then
		if state.ore == "whole" or state.bars == "whole" then
			return nil, true
		end
		local made = stalled(state, state.ore)
		if made then
			return made, false
		elseif state.loose == 0 and state.fed then
			-- It gets as far as a Forge.
			return joinForge(state), false
		end
		return joinDrill(state, "beltPath"), false
	elseif name == "forge" then
		-- For a goal of so many Forges, until there are enough; otherwise, until Sun Bars get to the Core.
		local wantsMore = haveOf(goal) == "forge"
		local isBroken = state.bars == "broken"
		-- A Forge was put beside the line, or its Drill's ore goes past it now: its way out is done, and nothing goes in.
		local isHungry = isBroken and state.joined and not state.fed
		if not wantsMore and state.bars == "whole" then
			return nil, true
		elseif state.drills == 0 then
			-- There is nothing for a Forge to work on.
			return Steps.evaluate("drill", state)
		elseif not wantsMore and state.bars ~= "none" then
			local made = stalled(state, state.bars)
			if made then
				return made, false
			elseif not isHungry then
				return joinForge(state), false
			elseif not state.feedable and state.forgeSpot == nil and state.drillTurn then
				return turn(state.drillTurn, "drillTurn"), false
			elseif state.feedable or (state.forgeSpot == nil and state.drillPrice == nil) then
				return build(state, "feed_forge", "belt", "hungryForge"), false
			elseif state.forgeSpot == nil then
				-- No Drill there is can be belted to it.
				return placeDrill(state), false
			end
		elseif state.forges == 0 and state.forgeSpot == nil and state.ore ~= "whole" then
			-- There is no belt to put one on, and no room in front of a Drill.
			return Steps.evaluate("belt", state)
		end
		-- Every line has a Forge already. A second one on the same Belt would get bars, which it can't use, and stop the
		-- line. So it goes on a line of its own: a new Drill's, or one that is still to be joined up.
		local needsLine = wantsMore and state.forges > 0 and state.forgeSpot == nil
		if needsLine and state.loose > 0 then
			return joinDrill(state, "ownPath"), false
		elseif needsLine and state.fed and isBroken then
			return joinForge(state), false
		elseif needsLine and state.drillPrice then
			return placeDrill(state), false
		elseif state.forgePrice and state.cash < state.forgePrice then
			return mine(state, "save_forge"), false
		elseif needsLine then
			-- No rock is free either.
			return build(state, "place_part", "forge"), false
		end
		local id = if state.forgeSpot == "drill" then "place_forge_drill" else "place_forge"
		return build(state, id, "forge", if state.forgeSpot then "forgeSpot" else nil), false
	elseif name == "watch" then
		if goal.item == "sunstone_ore" and goal.by == nil and not state.raw then
			-- After a Recore the floor may be built again with its Forges, which leave no ore to sell: what the player
			-- mines counts then.
			return if state.isHome then mine(state, "mine_ore") else Steps.goHome(state.standing), false
		end
		return step("watch"), false
	elseif name == "upgrade" then
		local part = haveOf(goal) or "forge"
		local isHere = state.partFloor == nil or state.partFloor == Steps.LAYER
		if state.lower > 0 then
			-- Deeper down there is no Sunstone to mine for it.
			if isHere and state.upgradePrice and state.cash < state.upgradePrice then
				local made = mine(state, "save_upgrade")
				made.part = part
				return made, false
			end
			local made = step("upgrade_part", "upgrade")
			made.part = part
			return made, false
		elseif part == "forge" then
			-- As for a goal of so many of them.
			return Steps.evaluate("forge", state)
		end
		-- Every one is at the Level already, but there aren't enough of them.
		return build(state, "place_part", part), false
	elseif name == "crafter" then
		if state.progress > 0 then
			return nil, true
		elseif state.crafters == 0 then
			return build(state, "place_crafter", "assembler"), false
		end
		return build(state, "feed_crafter", "belt", "crafter"), false
	elseif name == "lift" then
		if state.lifts > 0 or state.progress > 0 then
			return nil, true
		end
		return build(state, "place_lift", "lift"), false
	elseif name == "generator" then
		if state.generators > 0 then
			return nil, true
		end
		return build(state, "place_generator", "generator"), false
	elseif name == "floor" then
		local floor = state.itemFloor
		if floor == nil or state.standing == floor then
			return nil, true
		elseif state.standing == nil then
			return Steps.goHome(nil), false
		end
		local made = step("go_floor")
		made.anchor = `floor{floor}`
		return made, false
	end
	-- "cracker" is left to Leads, which knows the Geode rocks.
	return nil, false
end

-- The first of a quest's steps that isn't done, as its name, and what it asks for now. Nil when they are all done, or
-- the quest has none. Away from home, layer 1's steps send the player back first. "cracker" comes back with no step:
-- Leads says what that is.
function Steps.current(steps: { Name }?, state: State): (Name?, Step?)
	local list: { Name } = steps or {}
	for _, name in list do
		local made, done = Steps.evaluate(name, state)
		if not done then
			-- Generators, say, are on a deeper floor: the player goes there first, at its button.
			local away = if name == "upgrade" then state.partFloor else nil
			if away and away ~= Steps.LAYER then
				if state.standing == nil then
					return name, Steps.goHome(nil)
				elseif state.standing ~= away then
					local go = step("go_part")
					go.anchor = `floor{away}`
					return name, go
				end
				return name, made
			end
			if AT_HOME[name] and not state.isHome then
				return name, Steps.goHome(state.standing)
			end
			return name, made
		end
	end
	return nil, nil
end

return Steps
