--!strict
-- Things that come down for players to mine during events: meteors, which land on floors and ledges, and the Giant Geode,
-- which everyone hits together.

local Content = require("../content/Content")
local Grid = require("../sim/Grid")
local Hash = require("../sim/Hash")
local Mining = require("./Mining")
local Types = require("../sim/Types")
local Upgrades = require("./Upgrades")

export type Meteor = {
	-- The ore it gives: the ore of the layer it landed on.
	item: string,
	-- Hits it has had, and how many it takes.
	hits: number,
	needed: number,
}

export type Geode = {
	hits: number,
	needed: number,
	-- Hits by each player, by UserId.
	takers: { [number]: number },
	cracked: boolean,
}

export type Cell = { x: number, z: number }

local SPOT_ROLL = 1

local Strikes = {}

-- Meteors -------------------------------------------------------------------------------------------------------------

function Strikes.newMeteor(item: string, hits: number?): Meteor
	return { item = item, hits = 0, needed = hits or Content.events.meteor.hits }
end

function Strikes.isMinedOut(meteor: Meteor): boolean
	return meteor.hits >= meteor.needed
end

-- A player's hit on a meteor. It gives a burst of ore, or now and then a gem. A hit that finds the backpack full doesn't
-- count, so the meteor waits for them to sell.
function Strikes.hitMeteor(meteor: Meteor, tools: Mining.State, now: number, levels: Upgrades.Levels): Mining.Hit
	if Strikes.isMinedOut(meteor) or not Mining.swing(tools, now) then
		return { kind = "TooSoon" }
	end
	if Mining.room(tools, levels) <= 0 then
		return { kind = "BagFull" }
	end
	meteor.hits += 1
	local tuning = Content.events.meteor
	if meteor.hits % tuning.gemEvery == 0 then
		return Mining.gem(tools, true)
	end
	return Mining.give(tools, meteor.item, Upgrades.orePerHit(levels) * tuning.oreMultiplier, levels)
end

-- The ore of a layer: what its first ore node gives.
function Strikes.oreOf(layer: number): string?
	local floor = Content.floors[layer]
	local nodes: { Types.NodeDef } = if floor then floor.nodes else {}
	for _, node in nodes do
		if (node :: any).cycle == nil and node.item ~= "geode" then
			return node.item
		end
	end
	return if floor and floor.nodes[1] then floor.nodes[1].item else nil
end

-- Where meteors land on a floor: up to `want` spots of 2 x 2 cells, apart from each other, where `isFree` says nothing
-- is. The same `seed` and `salt` always give the same spots for the same floor.
function Strikes.spots(seed: number, salt: number, want: number, isFree: (x: number, z: number) -> boolean): { Cell }
	local found: { Cell } = {}
	local size = Content.nodeSize
	local function clear(x: number, z: number): boolean
		for _, other in found do
			if math.abs(other.x - x) <= size and math.abs(other.z - z) <= size then
				return false
			end
		end
		for cellZ = z, z + size - 1 do
			for cellX = x, x + size - 1 do
				if not isFree(cellX, cellZ) then
					return false
				end
			end
		end
		return true
	end
	for try = 1, Content.events.meteor.tries do
		if #found >= want then
			break
		end
		local roll = Hash.list({ seed, SPOT_ROLL, salt, try })
		local x = roll % (Grid.SIZE - size + 1)
		local z = roll // Grid.SIZE % (Grid.SIZE - size + 1)
		if clear(x, z) then
			table.insert(found, { x = x, z = z })
		end
	end
	return found
end

-- The Giant Geode ---------------------------------------------------------------------------------------------------

-- For this many players in the server.
function Strikes.newGeode(players: number): Geode
	local tuning = Content.events.giantGeode
	return {
		hits = 0,
		needed = math.max(tuning.leastHits, tuning.hitsPerPlayer * players),
		takers = {},
		cracked = false,
	}
end

-- A player's hit on it, which their pickaxe has to be ready for. Returns whether it counted, and whether it cracked it.
function Strikes.hitGeode(geode: Geode, userId: number, tools: Mining.State, now: number): (boolean, boolean)
	if geode.cracked or not Mining.swing(tools, now) then
		return false, false
	end
	geode.hits += 1
	geode.takers[userId] = (geode.takers[userId] or 0) + 1
	if geode.hits >= geode.needed then
		geode.cracked = true
		return true, true
	end
	return true, false
end

-- How many players have hit it so far: the crew its meter shows, so that it reads as something done together.
function Strikes.crew(geode: Geode): number
	local count = 0
	for _ in geode.takers do
		count += 1
	end
	return count
end

-- Who hit it since the meter was last sent, and where they stood, in whole studs: one entry for each player, the latest
-- hit's, and no more than `Strikes.MOST_HITTERS` of them, the earliest dropped first. Each client shows the others' hits.
export type Hitter = { user: number, x: number, y: number, z: number }

Strikes.MOST_HITTERS = 8

function Strikes.noteHitter(hitters: { Hitter }, user: number, x: number, y: number, z: number)
	for index, hitter in hitters do
		if hitter.user == user then
			table.remove(hitters, index)
			break
		end
	end
	table.insert(hitters, { user = user, x = math.round(x), y = math.round(y), z = math.round(z) })
	while #hitters > Strikes.MOST_HITTERS do
		table.remove(hitters, 1)
	end
end

-- Which of `stages` of breaking a strike shows, from 1, after `hits` of the `needed`: the next one at each equal share of
-- them. Meteors break down this way as well.
function Strikes.stageOf(hits: number, needed: number, stages: number): number
	if needed <= 0 then
		return stages
	end
	return math.clamp(1 + math.max(hits, 0) * stages // needed, 1, stages)
end

-- The Giant Geode's stage after `hits` of the `needed`.
function Strikes.geodeStage(hits: number, needed: number): number
	return Strikes.stageOf(hits, needed, Content.events.giantGeode.stages)
end

-- What each player who hit it gets when it cracks: gems that they sell on the spot.
function Strikes.prize(tools: Mining.State): { string }
	local gems: { string } = {}
	for _ = 1, Content.events.giantGeode.gems do
		local hit = Mining.gem(tools) :: any
		table.insert(gems, hit.item)
	end
	return gems
end

return Strikes
