--!strict
-- The pickaxe, the backpack and Hyper Veins.

local Content = require("../content/Content")
local Grid = require("../sim/Grid")
local Hash = require("../sim/Hash")
local Lookup = require("./Lookup")
local Types = require("../sim/Types")
local Upgrades = require("./Upgrades")

-- A player's pickaxe and backpack.
export type State = {
	-- Hash of this and a counter decides each gem, unless `fresh` does: the server's random numbers, of 32 bits each. See
	-- Luck.Clock.
	seed: number,
	fresh: (() -> number)?,
	-- How many of each item are in the backpack.
	bag: { [string]: number },
	-- When the pickaxe last hit.
	hitAt: number?,
	-- Hits on geode nodes, ever.
	geodeHits: number,
	-- Hits on mixed veins, ever.
	mixedHits: number,
	-- The recipes that quests have unlocked, by id, to know which gems a geode can hold. Nil for none.
	recipes: { [string]: boolean }?,
	-- Gems from anything but a geode node, ever: meteors and prizes.
	gems: number,
}

export type Hit =
	-- The pickaxe is still swinging.
	{ kind: "TooSoon" }
	-- The backpack has no room.
	| { kind: "BagFull" }
	| { kind: "Ore", item: string, count: number }
	-- A geode that needs `left` more hits.
	| { kind: "Crack", left: number }
	| { kind: "Gem", item: string }

-- A plot's Hyper Veins.
export type Veins = {
	seed: number,
	-- How many there have been.
	count: number,
	nextAt: number,
	active: Vein?,
}

export type Vein = { floor: number, node: Types.NodeDef, endsAt: number, hits: number }

export type VeinEvent = { kind: "VeinStarted", vein: Vein } | { kind: "VeinEnded", vein: Vein }

-- Sets apart the different things rolled with one seed.
local GEM_ROLL, WAIT_ROLL, NODE_ROLL, OTHER_GEM_ROLL = 1, 2, 3, 4

local Mining = {}

-- The pickaxe -----------------------------------------------------------------------------------------------------

function Mining.new(seed: number, fresh: (() -> number)?): State
	return { seed = seed, fresh = fresh, bag = {}, hitAt = nil, geodeHits = 0, mixedHits = 0, gems = 0 }
end

function Mining.bagCount(state: State): number
	local total = 0
	for _, count in state.bag do
		total += count
	end
	return total
end

-- Which recipe's gems a geode holds: the first in the list that the player has unlocked, or else the last.
function Mining.geodeRecipe(unlocked: { [string]: boolean }?): string
	local recipes = Content.handTools.geode.recipes
	for _, id in recipes do
		if unlocked and unlocked[id] then
			return id
		end
	end
	return recipes[#recipes]
end

-- The gem inside the geode cracked by the player's `hits`th hit on one. `roll` sets apart gems from other places.
local function rollGem(state: State, hits: number, salt: number?): string
	local fresh = state.fresh
	local recipe = Lookup.recipes[Mining.geodeRecipe(state.recipes)]
	local weighted = assert(recipe.weighted, "geodes have nothing in them")
	local total = 0
	for _, entry in weighted do
		total += entry.weight
	end
	local roll = (if fresh then fresh() else Hash.list({ state.seed, salt or GEM_ROLL, hits })) % total
	for _, entry in weighted do
		roll -= entry.weight
		if roll < 0 then
			return entry.item
		end
	end
	error("the weights don't add up")
end

-- Hits a node that gives `item`, or on a mixed vein, what its `cycle` has next. `now` is in seconds. A hit that finds the
-- backpack full doesn't count towards a geode or a cycle, and one with room for only some of its ore takes that much.
function Mining.hit(
	state: State,
	now: number,
	item: string,
	levels: Upgrades.Levels,
	isHyperVein: boolean?,
	cycle: { string }?
): Hit
	local tools = Content.handTools
	if not Mining.swing(state, now) then
		return { kind = "TooSoon" }
	end
	local room = Mining.room(state, levels)
	if room <= 0 then
		return { kind = "BagFull" }
	end

	if Lookup.items[item].kind == "geode" then
		state.geodeHits += 1
		local left = -state.geodeHits % tools.geode.hitsToCrack
		if left > 0 then
			return { kind = "Crack", left = left }
		end
		local gem = rollGem(state, state.geodeHits)
		state.bag[gem] = (state.bag[gem] or 0) + 1
		return { kind = "Gem", item = gem }
	end

	local ore = Upgrades.orePerHit(levels)
	if isHyperVein then
		ore *= tools.hyperVein.oreMultiplier
	end
	local gives = item
	if cycle then
		gives = cycle[state.mixedHits % #cycle + 1]
		state.mixedHits += 1
	end
	return Mining.give(state, gives, ore, levels)
end

-- Whether the pickaxe has cooled down since its last hit. If it has, this is the next one. `now` is in seconds.
function Mining.swing(state: State, now: number): boolean
	local pickaxe = Content.handTools.pickaxe
	local hitAt = state.hitAt
	if hitAt and now < hitAt + pickaxe.cooldownSeconds - pickaxe.toleranceSeconds then
		return false
	end
	state.hitAt = now
	return true
end

-- How many more items fit in the backpack.
function Mining.room(state: State, levels: Upgrades.Levels): number
	return math.max(0, Upgrades.slots(levels) - Mining.bagCount(state))
end

-- Puts as much ore as fits in the backpack.
function Mining.give(state: State, item: string, count: number, levels: Upgrades.Levels): Hit
	local fits = math.min(count, Mining.room(state, levels))
	if fits <= 0 then
		return { kind = "BagFull" }
	end
	state.bag[item] = (state.bag[item] or 0) + fits
	return { kind = "Ore", item = item, count = fits }
end

-- A random gem, with the Geode Cracker's weights, that isn't from a geode node: from a meteor or a prize. With `bag`,
-- it goes in the backpack even if it is full.
function Mining.gem(state: State, bag: boolean?): Hit
	state.gems += 1
	local gem = rollGem(state, state.gems, OTHER_GEM_ROLL)
	if bag then
		state.bag[gem] = (state.bag[gem] or 0) + 1
	end
	return { kind = "Gem", item = gem }
end

-- Empties the backpack. Returns what was in it as the simulation counts what it sells, for Progress.applySales and
-- Wallet.earn.
function Mining.sell(state: State): Types.Counts
	local sold: Types.Counts = {}
	for item, count in state.bag do
		sold[item] = { [Lookup.PLAIN] = count }
	end
	state.bag = {}
	return sold
end

-- Hyper Veins -----------------------------------------------------------------------------------------------------

-- The time from one vein, the player's `count`th, to the next.
local function wait(seed: number, count: number): number
	local tuning = Content.handTools.hyperVein
	local spread = tuning.maxIntervalSeconds - tuning.minIntervalSeconds
	return tuning.minIntervalSeconds + Hash.list({ seed, WAIT_ROLL, count }) % (spread + 1)
end

-- `now` is in seconds, on a clock that only runs while the owner is in the server.
function Mining.newVeins(seed: number, now: number): Veins
	return { seed = seed, count = 0, nextAt = now + wait(seed, 0), active = nil }
end

-- Starts a vein when one is due, and ends it when its time is up. Call it at least once a second. `floors` are the
-- floors it may be on, and `rate` is how many times as often as usual they come. While `busy` (a server event is on),
-- one that falls due waits, and comes a while after, so that they don't pile up.
function Mining.stepVeins(veins: Veins, now: number, floors: { number }, rate: number?, busy: boolean?): VeinEvent?
	local active = veins.active
	if active then
		if now < active.endsAt then
			return nil
		end
		veins.active = nil
		return { kind = "VeinEnded", vein = active }
	elseif now < veins.nextAt then
		return nil
	elseif busy then
		veins.nextAt = now + Content.handTools.hyperVein.waitSeconds
		return nil
	end

	local choices: { { floor: number, node: Types.NodeDef } } = {}
	for _, floor in floors do
		local nodes: { Types.NodeDef } = if Content.floors[floor] then Content.floors[floor].nodes else {}
		for _, node in nodes do
			if Lookup.items[node.item].kind == "ore" then
				table.insert(choices, { floor = floor, node = node })
			end
		end
	end
	if #choices == 0 then
		return nil
	end
	veins.count += 1
	veins.nextAt = now + wait(veins.seed, veins.count) / (rate or 1)
	local choice = choices[Hash.list({ veins.seed, NODE_ROLL, veins.count }) % #choices + 1]
	local vein: Vein = {
		floor = choice.floor,
		node = choice.node,
		endsAt = now + Content.handTools.hyperVein.durationSeconds,
		hits = 0,
	}
	veins.active = vein
	return { kind = "VeinStarted", vein = vein }
end

-- Counts a hit on a vein. Returns whether it is the one that overcharges the vein's floor. Count it even when the
-- backpack is full.
function Mining.hitVein(vein: Vein): boolean
	vein.hits += 1
	return vein.hits == Content.handTools.hyperVein.hitsToOvercharge
end

-- The command that overcharges a floor: every drill and machine on it, out of a plot's buildings. `tick` is the plot's.
function Mining.overcharge(buildings: { Types.BuildingInfo }, floor: number, tick: number): Types.Command
	local tuning = Content.handTools.hyperVein
	local ids: { number } = {}
	for _, building in buildings do
		local kind = Lookup.buildings[building.typeId].kind
		if building.floor == floor and (kind == "drill" or kind == "machine") then
			table.insert(ids, building.id)
		end
	end
	return {
		kind = "Boost",
		buildingIds = ids,
		permille = tuning.overchargePermille,
		untilTick = tick + tuning.overchargeSeconds * Grid.TICKS_PER_SECOND,
	}
end

return Mining
