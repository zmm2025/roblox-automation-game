--!strict
-- What to point at for a quest that needs more than the layer-1 guide knows: a gem quest, whose gems come out of the
-- Geode rocks. A Drill on a Geode rock sends out whole Geodes; a Geode Cracker on its belt turns each into a gem, and so
-- do six hits by hand. Once the Cracker is unlocked the guide teaches that line, and never sends the player to hit rocks
-- by hand to finish the quest. Like Steps, it only goes by how things stand now. No Roblox APIs, so the tests run it
-- under Lune.

local Steps = require("./Steps")

-- How the Geode rocks on the floor that has them are joined up: no Drill on one, Drills whose Geodes don't go through a
-- Cracker, Drills whose Geodes go through a Cracker that gets nowhere, or a Drill whose Geodes go through a Cracker and
-- on to be sold.
export type GeodeLine = "none" | "broken" | "cracked" | "whole"

export type GemState = {
	isBuilding: boolean,
	-- The floor the player is standing on has Geode rocks.
	hasGeodes: boolean,
	-- The nearest layer that has, for a player standing somewhere without.
	geodeLayer: number?,
	-- Whether the Geode Cracker is unlocked.
	crackerOpen: boolean,
	-- Geode Crackers built on the floor with the Geodes, and Drills on its Geode rocks.
	crackers: number,
	geodeDrills: number,
	line: GeodeLine,
	-- What they have, and what the next Drill and Geode Cracker cost there. Nil when there's nowhere for one.
	cash: number,
	drillPrice: number?,
	crackerPrice: number?,
	-- Whether there is somewhere to show for a Geode Cracker on a Geode Drill's line, and a way for a belt from a
	-- Cracker to the Core.
	crackerSpot: boolean,
	crackerPath: boolean,
	-- Gems in the backpack, how many more the quest wants, and whether the backpack is full.
	gems: number,
	left: number,
	bagFull: boolean,
	-- Whether they've cracked a Geode by hand since this quest began: then they know how, and aren't told again.
	cracked: boolean,
}

local Leads = {}

local function step(id: string, target: Steps.Target?, patient: boolean?): Steps.Step
	return { id = id, target = target, pick = nil, part = nil, anchor = nil, patient = patient == true }
end

local function build(id: string, part: string, target: Steps.Target): Steps.Step
	local made = step(id, target)
	made.pick = part
	return made
end

-- The next thing to do for a quest to sell gems, or nil when gems are already on their way or the player knows what
-- to do. `held` is the part in hand.
function Leads.gem(state: GemState, held: string?): Steps.Step?
	local function pick(made: Steps.Step): Steps.Step
		if made.pick == held then
			made.pick = nil
		end
		return made
	end
	if state.gems > 0 and (state.gems >= state.left or state.bagFull) then
		return step("sell_gems", "core")
	elseif state.line == "whole" then
		return nil
	elseif not state.hasGeodes then
		local made = step("find_geodes", nil, true)
		made.anchor = if state.geodeLayer then `floor{state.geodeLayer}` else nil
		return made
	elseif state.crackerOpen then
		if state.geodeDrills == 0 then
			if state.drillPrice and state.cash >= state.drillPrice then
				return pick(build("gem_drill", "drill", "geodeSpot"))
			end
			return step("gem_save", nil, true)
		elseif state.line == "broken" then
			if state.crackers > 0 then
				-- One is built already: join the Geodes up to it rather than buy another.
				return step("geode_line", "cracker")
			elseif state.crackerPrice and state.cash >= state.crackerPrice and state.crackerSpot then
				return pick(build("gem_cracker", "cracker", "crackerSpot"))
			elseif state.crackerPrice and state.cash < state.crackerPrice then
				return step("gem_save", nil, true)
			end
			-- Nowhere to show for one: nothing to say that would help.
			return nil
		end
		-- Through a Cracker, but on to nowhere.
		if state.crackerPath then
			return pick(build("gem_join", "belt", "crackerPath"))
		end
		return step("gem_join", "cracker")
	elseif state.cracked then
		-- They know how now. The quest card says how far along they are.
		return nil
	elseif state.isBuilding then
		local made = step("leave_build_geode", nil, true)
		made.anchor = "done"
		return made
	end
	return step("gem_by_hand", "geode")
end

return Leads
