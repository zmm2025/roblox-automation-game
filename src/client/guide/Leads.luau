--!strict
-- What to point at for a quest that needs more than the layer-1 guide knows: a gem quest, whose gems come out of the
-- Geode rocks, by hand or through a Geode Cracker. Like Steps, it only goes by how things stand now. No Roblox APIs, so
-- the tests run it under Lune.

local Steps = require("./Steps")

-- How a floor's Geode rocks are joined up: no Drill on one, Drills that get nowhere useful, or a Drill whose Geodes go
-- through a Cracker and on to be sold.
export type GeodeLine = "none" | "broken" | "whole"

export type GemState = {
	isBuilding: boolean,
	-- The floor the player is standing on has Geode rocks.
	hasGeodes: boolean,
	-- The nearest layer that has, for a player standing somewhere without.
	geodeLayer: number?,
	-- Geode Crackers built on this floor.
	crackers: number,
	geodeDrills: number,
	line: GeodeLine,
	-- Gems in the backpack, how many more the quest wants, and whether the backpack is full.
	gems: number,
	left: number,
	bagFull: boolean,
}

local Leads = {}

local function step(id: string, target: Steps.Target?): Steps.Step
	return { id = id, target = target, pick = nil, part = nil, anchor = nil, patient = false }
end

-- The next thing to do for a quest to sell gems, or nil when gems are already on their way.
function Leads.gem(state: GemState): Steps.Step?
	if state.gems > 0 and (state.gems >= state.left or state.bagFull) then
		return step("sell_gems", "core")
	elseif state.line == "whole" then
		return nil
	elseif not state.hasGeodes then
		local made = step("find_geodes")
		made.anchor = if state.geodeLayer then `floor{state.geodeLayer}` else nil
		return made
	elseif state.crackers > 0 then
		-- The Cracker is built: what it needs is a Drill on a Geode rock and a belt into it.
		return step("geode_line", if state.geodeDrills == 0 then "geodeSpot" else "cracker")
	elseif state.isBuilding then
		local made = step("leave_build_geode")
		made.anchor = "done"
		return made
	end
	return step("mine_geode", "geode")
end

return Leads
