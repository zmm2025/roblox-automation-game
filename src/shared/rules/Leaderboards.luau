--!strict
-- The three boards on the Top Level: Deepest Mine, Richest Miner and Rarest Find, for the players in this server only.
-- The server works the lists out from what it knows of each player (see server/play/LeaderboardService) and sends them;
-- clients only draw them (see client/play/Leaderboards). Nothing here is saved. Pure, so it can be tested.
--   local standing = Leaderboards.standing(userId, name, data)
--   memory = Leaderboards.remember(memory, standing, nextCount)
--   local boards = Leaderboards.build({ standing })

local Content = require("../content/Content")
local Lookup = require("./Lookup")

-- A rare thing a player has found: an item with its variant.
export type Find = { item: string, variant: string }

-- What the boards need to know about one player.
export type Standing = {
	user: number,
	name: string,
	-- The deepest layer they have reached, counting the ones done before a Recore.
	deepest: number,
	recores: number,
	-- When this server first saw them at `deepest`, by a count that only goes up: lower got there first.
	reachedAt: number,
	-- All the cash they have earned.
	lifetime: number,
	find: Find?,
	-- When this server first saw them with `find`, by the same count.
	foundAt: number,
}

-- What a server remembers of a player while they are in it, so that a Recore never lowers their place.
export type Memory = { deepest: number, reachedAt: number, find: Find?, foundAt: number }

-- One row on a board. `place` is shared by players who tie. `value` is the layer, the cash, or the find's sell value;
-- `extra` is the Recores on Deepest Mine and 0 elsewhere. `item` and `variant` are only on Rarest Find, and missing for
-- a player who has found nothing yet.
export type Row = {
	user: number,
	name: string,
	place: number,
	value: number,
	extra: number,
	item: string?,
	variant: string?,
}

export type Boards = { deepest: { Row }, richest: { Row }, rarest: { Row } }

local Leaderboards = {}

-- The boards, by the names of their models on the Top Level.
Leaderboards.BOARDS = table.freeze({
	{ key = "deepest", model = "LeaderboardDeepest" },
	{ key = "richest", model = "LeaderboardRichest" },
	{ key = "rarest", model = "LeaderboardRarest" },
})
-- The parts of each board model that get a SurfaceGui.
Leaderboards.SCREEN = "Screen"
Leaderboards.HEADER = "Header"
-- A board shows the server's players, and a server holds six.
Leaderboards.MOST_ROWS = 6
-- The server sends the lists no more often than this, and only when they have changed.
Leaderboards.SEND_SECONDS = 5

-- How rare a variant is: 1 for the plain one, and up from there in the order of Content.variants.
local function tierOf(variant: string): number
	for index, def in Content.variants do
		if def.id == variant then
			return index
		end
	end
	return 0
end

-- A find's sell value: its item's value times its variant's multiplier.
function Leaderboards.findValue(find: Find): number
	local item, variant = Lookup.items[find.item], Lookup.variants[find.variant]
	if item == nil or variant == nil then
		return 0
	end
	return item.value * variant.multiplier
end

-- Whether a Collection entry counts as a find: any rare variant, and a gem out of a Geode even when plain.
local function counts(item: string, variant: string): boolean
	local def = Lookup.items[item]
	if def == nil or Lookup.variants[variant] == nil then
		return false
	end
	return variant ~= Lookup.PLAIN or def.kind == "gem"
end

-- Whether `a` is a better find than `b`: a higher sell value with its variant, then a rarer variant, then the order of
-- the item ids, so that the answer never depends on the order a table is walked in.
local function rarer(a: Find, b: Find): boolean
	local valueA, valueB = Leaderboards.findValue(a), Leaderboards.findValue(b)
	if valueA ~= valueB then
		return valueA > valueB
	end
	local tierA, tierB = tierOf(a.variant), tierOf(b.variant)
	if tierA ~= tierB then
		return tierA > tierB
	end
	return a.item < b.item
end

-- The rarest thing in a player's Collection (rules/Codex state), or nil when nothing in it counts as a find.
function Leaderboards.bestFind(codex: { [string]: { [string]: boolean } }): Find?
	local best: Find? = nil
	for item, variants in codex do
		for variant in variants do
			if counts(item, variant) then
				local find = { item = item, variant = variant }
				if best == nil or rarer(find, best) then
					best = find
				end
			end
		end
	end
	return best
end

-- What a player's saved data says for the boards. `data` has the shape of server/save/SaveShape's Data. `reachedAt`
-- and `foundAt` are 0 until `remember` fills them in.
function Leaderboards.standing(user: number, name: string, data: any): Standing
	local progress = data.progress
	return {
		user = user,
		name = name,
		deepest = Leaderboards.reached(progress),
		recores = progress.recores or 0,
		reachedAt = 0,
		lifetime = math.floor(data.wallet.lifetime or 0),
		find = Leaderboards.bestFind(data.codex or {}),
		foundAt = 0,
	}
end

local function sameFind(a: Find?, b: Find?): boolean
	if a == nil or b == nil then
		return a == b
	end
	return a.item == b.item and a.variant == b.variant
end

-- Adds what this server has seen of a player to their standing, and returns what to remember next time. The deepest
-- layer never goes down while they are here, as a Recore before a layer is done would lower what the save says.
-- `reachedAt` and `foundAt` stay as first seen until the layer or the find changes. `nextCount` gives a number higher
-- than any before.
function Leaderboards.remember(memory: Memory?, standing: Standing, nextCount: () -> number): Memory
	local kept: Memory
	if memory == nil then
		kept = { deepest = standing.deepest, reachedAt = nextCount(), find = standing.find, foundAt = nextCount() }
	else
		kept = table.clone(memory)
		if standing.deepest > kept.deepest then
			kept.deepest = standing.deepest
			kept.reachedAt = nextCount()
		end
		if not sameFind(standing.find, kept.find) then
			kept.find = standing.find
			kept.foundAt = nextCount()
		end
	end
	standing.deepest = kept.deepest
	standing.reachedAt = kept.reachedAt
	standing.foundAt = kept.foundAt
	return kept
end

-- The deepest layer a player has reached. A Recore starts them on layer 1 again, but the layers they had done still
-- count.
function Leaderboards.reached(progress: { deepest: number, cleared: number? }): number
	return math.max(progress.deepest or 1, progress.cleared or 0)
end

-- Sorts standings by `before`, which says whether one ranks above another, with UserId last so that every order is
-- the same on every run. Players for whom `same` holds share a place: 1, 1, 3.
local function rank(
	standings: { Standing },
	before: (a: Standing, b: Standing) -> boolean?,
	row: (standing: Standing) -> Row
): { Row }
	local sorted = table.clone(standings)
	table.sort(sorted, function(a, b)
		local result = before(a, b)
		if result == nil then
			return a.user < b.user
		end
		return result
	end)
	local rows: { Row } = {}
	for index, standing in sorted do
		if index > Leaderboards.MOST_ROWS then
			break
		end
		local made = row(standing)
		local previous = rows[index - 1]
		local tied = previous ~= nil and before(sorted[index - 1], standing) == nil
		made.place = if tied then previous.place else index
		table.insert(rows, made)
	end
	return rows
end

-- Nil when neither ranks above the other.
local function compare(a: number, b: number, higherFirst: boolean): boolean?
	if a == b then
		return nil
	end
	return if higherFirst then a > b else a < b
end

local function deepestFirst(a: Standing, b: Standing): boolean?
	local result = compare(a.deepest, b.deepest, true)
	if result == nil then
		result = compare(a.recores, b.recores, true)
	end
	if result == nil then
		result = compare(a.reachedAt, b.reachedAt, false)
	end
	return result
end

local function richestFirst(a: Standing, b: Standing): boolean?
	return compare(a.lifetime, b.lifetime, true)
end

local function rarestFirst(a: Standing, b: Standing): boolean?
	local findA, findB = a.find, b.find
	if findA == nil or findB == nil then
		-- Anyone with a find is above anyone without.
		return if findA == nil and findB == nil then nil else findA ~= nil
	end
	local result = compare(Leaderboards.findValue(findA), Leaderboards.findValue(findB), true)
	if result == nil then
		result = compare(tierOf(findA.variant), tierOf(findB.variant), true)
	end
	if result == nil then
		result = compare(a.foundAt, b.foundAt, false)
	end
	return result
end

-- The three boards' rows, at most MOST_ROWS each, top first.
function Leaderboards.build(standings: { Standing }): Boards
	return {
		deepest = rank(standings, deepestFirst, function(standing)
			return {
				user = standing.user,
				name = standing.name,
				place = 0,
				value = standing.deepest,
				extra = standing.recores,
			}
		end),
		richest = rank(standings, richestFirst, function(standing)
			return { user = standing.user, name = standing.name, place = 0, value = standing.lifetime, extra = 0 }
		end),
		rarest = rank(standings, rarestFirst, function(standing)
			local find = standing.find
			return {
				user = standing.user,
				name = standing.name,
				place = 0,
				value = if find then Leaderboards.findValue(find) else 0,
				extra = 0,
				item = if find then find.item else nil,
				variant = if find then find.variant else nil,
			}
		end),
	}
end

local function sameRows(a: { Row }, b: { Row }): boolean
	if #a ~= #b then
		return false
	end
	for index, row in a do
		local other = b[index]
		if
			row.user ~= other.user
			or row.name ~= other.name
			or row.place ~= other.place
			or row.value ~= other.value
			or row.extra ~= other.extra
			or row.item ~= other.item
			or row.variant ~= other.variant
		then
			return false
		end
	end
	return true
end

-- Whether two sets of boards show the same, so that nothing needs sending.
function Leaderboards.same(a: Boards?, b: Boards?): boolean
	if a == nil or b == nil then
		return a == b
	end
	return sameRows(a.deepest, b.deepest) and sameRows(a.richest, b.richest) and sameRows(a.rarest, b.rarest)
end

return Leaderboards
