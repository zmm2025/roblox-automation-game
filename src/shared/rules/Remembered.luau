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
	-- Notes (Strings.tutorial) and tips (Strings.tips) that have been said once, done or tapped away.
	told: { string },
	-- The floor they were last on, or 0 when that isn't known.
	floor: number,
}

local Remembered = {
	-- No more than this many of each are kept.
	MOST_SLOTS = 16,
	MOST_TOLD = 96,
}

local buildings: { [string]: boolean } = {}
for _, def in Content.buildings do
	buildings[def.id] = true
end

-- Everything that can be told: the notes in Strings.tutorial and the tips in Strings.tips, and those of the guide's tips
-- that count apart for each building or upgrade they name, such as "shop_upgrade_core_boost" (client/guide/Advice).
local sayable: { [string]: boolean } = {}
for _, words in { Strings.tutorial, Strings.tips } :: { any } do
	for id in words do
		sayable[id] = true
	end
end
for _, def in Content.buildings do
	-- One that goes up a Level by itself, rather than with the Belts.
	if #def.tiers > 1 and def.kind ~= "belt" and def.tiersWith == nil then
		sayable[`upgrade_part_{def.id}`] = true
		sayable[`bottleneck_more_{def.id}`] = true
	end
end
for id in Content.upgrades do
	sayable[`shop_upgrade_{id}`] = true
end

-- Every id that can be told, for the tests.
Remembered.SAYABLE = sayable

-- Whether an id can be told. Anything else isn't kept.
function Remembered.isSayable(id: string): boolean
	return sayable[id] == true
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
