--!strict
-- What the game remembers about how a player plays, from one visit to the next: where each building sits on their Build
-- bar, which first-time notes and tips they have had, and the floor they were last on. Only ids and numbers, all from
-- the content tables, so a client can't fill a save with anything else. Saved with their progress.
--   Remembered.clean({ hotbar = { "drill", "belt" }, told = { "travel" }, floor = 3 })

local Content = require("../content/Content")
local Strings = require("../content/Strings")

export type State = {
	-- Building ids, slot by slot, as the Build bar last had them.
	hotbar: { string },
	-- Notes (Strings.notes) and tips (Strings.tips) that have been said once, done or tapped away.
	told: { string },
	-- The floor they were last on, or 0 when that isn't known.
	floor: number,
}

local Remembered = {
	-- No more than this many of each are kept.
	MOST_SLOTS = 16,
	MOST_TOLD = 64,
}

local buildings: { [string]: boolean } = {}
for _, def in Content.buildings do
	buildings[def.id] = true
end

-- Whether an id can be told: a note in Strings.notes or a tip in Strings.tips. Anything else isn't kept, such as a step of
-- the guide's in Strings.tutorial, which goes by how things stand.
function Remembered.isSayable(id: string): boolean
	return (Strings.notes :: any)[id] ~= nil or (Strings.tips :: any)[id] ~= nil
end

function Remembered.new(): State
	return { hotbar = {}, told = {}, floor = 0 }
end

-- Ids from a list that pass `keep`, once each, up to `most`.
local function ids(raw: any, keep: (string) -> boolean, most: number): { string }
	local list: { string } = {}
	if type(raw) ~= "table" then
		return list
	end
	local seen: { [string]: boolean } = {}
	for _, id in ipairs(raw) do
		if #list >= most then
			break
		elseif type(id) == "string" and not seen[id] and keep(id) then
			seen[id] = true
			table.insert(list, id)
		end
	end
	return list
end

-- Makes anything into what can be kept: what a client sends, or what was saved. What's missing or wrong is left out.
function Remembered.clean(raw: any): State
	local from = if type(raw) == "table" then raw else {}
	local floor = from.floor
	return {
		hotbar = ids(from.hotbar, function(id)
			return buildings[id] == true
		end, Remembered.MOST_SLOTS),
		told = ids(from.told, Remembered.isSayable, Remembered.MOST_TOLD),
		floor = if type(floor) == "number" and floor == floor
			then math.clamp(math.floor(floor), 0, #Content.floors)
			else 0,
	}
end

-- Puts it in a player's saved data, where `saved` is the table it lives in.
function Remembered.write(saved: State, state: State)
	local clean = Remembered.clean(state)
	saved.hotbar = clean.hotbar
	saved.told = clean.told
	saved.floor = clean.floor
end

-- Whether something has been said, done or tapped away.
function Remembered.isTold(state: State, id: string): boolean
	return table.find(state.told, id) ~= nil
end

return Remembered
