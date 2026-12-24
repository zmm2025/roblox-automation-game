--!strict
-- Which of the guide's tips to give, and when. A tip is for something the player may like to do and can do now, never
-- for what the quest under way asks for: a building that can go up a Level and an upgrade in the Shop, each the first
-- time they can pay for one, and the way between layers. Each comes once ever, in a quiet moment, one after another.
-- What the player has done already needs no tip. It watches nothing itself, so the tests run it under Lune.
--   local wants, done = Advice.wants(facts)
--   local want = Advice.pick(state, now, isQuiet, wants, Tips.isOver)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Prices = require(ReplicatedStorage.Shared.rules.Prices)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)

-- A tip: the id of its words (Strings.tips), a key of its own so that it counts apart, and the building or upgrade that
-- it names.
export type Want = {
	words: string,
	key: string,
	name: string?,
	-- Whether it may come up while the player is busy too.
	anytime: boolean?,
}

-- For each kind of building there is, its highest Level and the lowest on each floor.
export type Built = { [string]: { highest: number, lowest: { [number]: number } } }

export type Facts = {
	cash: number,
	built: Built,
	-- The Level that buildings may go up to, and the upgrades' levels and how far quests have put them on sale.
	tiers: { [string]: number },
	levels: Upgrades.Levels,
	tracks: { [string]: number },
	deepest: number,
}

export type State = { quietSince: number?, current: string? }

local Advice = {}

-- How long nothing has to have been going on before one comes up.
Advice.QUIET_SECONDS = 3

-- The upgrades worth a tip, in this order. What Sparks buy has a tip of its own (ui/SparkShop).
local WORTH = { "pickaxe_power", "core_boost", "belt_speed", "bigger_bag" }

-- The level each upgrade gets to with none bought.
local given: { [string]: number } = {}
for id, levels in Content.upgrades do
	local level = 1
	while levels[level + 1] and levels[level + 1].price == nil do
		level += 1
	end
	given[id] = level
end

-- The kinds of building that go up a Level one by one, in the order they are listed.
local kinds: { string } = {}
for _, def in Content.buildings do
	if #def.tiers > 1 and not Upgrades.isLane(def.id) then
		table.insert(kinds, def.id)
	end
end

function Advice.new(): State
	return { quietSince = nil, current = nil }
end

-- Adds a building to what there is.
function Advice.add(built: Built, typeId: string, floor: number, tier: number)
	local kind = built[typeId]
	if kind == nil then
		kind = { highest = tier, lowest = {} }
		built[typeId] = kind
	end
	kind.highest = math.max(kind.highest, tier)
	kind.lowest[floor] = math.min(kind.lowest[floor] or tier, tier)
end

local function keyOf(words: string, name: string): string
	return `{words}_{name}`
end

-- Whether some building of a kind can go up a Level that the player can pay for.
local function canRaise(facts: Facts, typeId: string): boolean
	local kind = facts.built[typeId]
	local most = facts.tiers[typeId] or 1
	if kind == nil then
		return false
	end
	for floor, tier in kind.lowest do
		if tier < most and Prices.upgrade(typeId, floor, tier + 1) <= facts.cash then
			return true
		end
	end
	return false
end

-- The tips that fit now, the first one first, and the keys of those that need no saying any more, as the player has done
-- what they say.
function Advice.wants(facts: Facts): ({ Want }, { string })
	local wants: { Want }, done: { string } = {}, {}
	for _, typeId in kinds do
		local key = keyOf("upgrade_part", typeId)
		local kind = facts.built[typeId]
		if kind and kind.highest > 1 then
			table.insert(done, key)
		elseif canRaise(facts, typeId) then
			table.insert(wants, { words = "upgrade_part", key = key, name = typeId })
		end
	end
	local funds = { cash = facts.cash, sparks = 0 }
	for _, id in WORTH do
		local key = keyOf("shop_upgrade", id)
		if (facts.levels[id] or 1) > given[id] then
			table.insert(done, key)
		elseif Upgrades.canBuy(facts.levels, id, funds, { tracks = facts.tracks } :: any) then
			table.insert(wants, { words = "shop_upgrade", key = key, name = id })
		end
	end
	if facts.deepest >= 2 then
		table.insert(wants, { words = "travel", key = "travel" })
	end
	return wants, done
end

-- The tip to give now, if any. One that is up stays for as long as it fits. `isQuiet` is whether nothing is asked of the
-- player and nothing else is going on, and `isOver` whether a tip isn't to come (again).
function Advice.pick(
	state: State,
	now: number,
	isQuiet: boolean,
	wants: { Want },
	isOver: (key: string) -> boolean
): Want?
	state.quietSince = if isQuiet then state.quietSince or now else nil
	for _, want in wants do
		if want.key == state.current and not isOver(want.key) then
			return want
		end
	end
	state.current = nil
	local since = state.quietSince
	local settled = since ~= nil and now - since >= Advice.QUIET_SECONDS
	for _, want in wants do
		if (settled or want.anytime) and not isOver(want.key) then
			state.current = want.key
			return want
		end
	end
	return nil
end

return Advice
