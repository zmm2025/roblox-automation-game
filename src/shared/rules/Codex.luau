--!strict
-- Which items and variants a player has come across, and which of those they have collected the reward for.

local Content = require("../content/Content")
local Lookup = require("./Lookup")
local Progress = require("./Progress")
local Types = require("../sim/Types")

-- By item id, then variant id: false when found, and true once claimed. Plain data, to be saved as it is.
export type State = { [string]: { [string]: boolean } }

export type Entry = { item: string, variant: string }

local Codex = {}

-- How many entries there are to find.
Codex.TOTAL = #Content.items * #Content.variants

function Codex.new(): State
	return {}
end

-- Adds everything in some counts that isn't there yet. Returns what it added.
function Codex.find(state: State, counts: Types.Counts): { Entry }
	local found: { Entry } = {}
	for item, variants in counts do
		for variant, count in variants do
			local entries = state[item]
			if count > 0 and (entries == nil or entries[variant] == nil) then
				entries = entries or {}
				state[item] = entries
				entries[variant] = false
				table.insert(found, { item = item, variant = variant })
			end
		end
	end
	return found
end

-- Claims an entry. Returns the Sparks it pays, or nil when it hasn't been found or has been claimed already.
function Codex.claim(state: State, entry: Entry): number?
	local entries = state[entry.item]
	if entries == nil or entries[entry.variant] ~= false or Lookup.variants[entry.variant] == nil then
		return nil
	end
	entries[entry.variant] = true
	return Progress.claimSparks(entry.variant)
end

-- How many entries have been found, and how many of those claimed.
function Codex.count(state: State): (number, number)
	local found, claimed = 0, 0
	for _, entries in state do
		for _, isClaimed in entries do
			found += 1
			if isClaimed then
				claimed += 1
			end
		end
	end
	return found, claimed
end

return Codex
