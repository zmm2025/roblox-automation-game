--!strict

local Content = require("../../../src/shared/content/Content")
local Lookup = require("../../../src/shared/rules/Lookup")
local Mining = require("../../../src/shared/rules/Mining")
local Strikes = require("../../../src/shared/rules/Strikes")
local Upgrades = require("../../../src/shared/rules/Upgrades")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local METEOR = Content.events.meteor
local GEODE = Content.events.giantGeode

local function levels(pickaxe: number, bag: number): Upgrades.Levels
	return { pickaxe_power = pickaxe, bigger_bag = bag, offline_vault = 1 }
end

describe("meteors", function()
	it("give bursts of their layer's ore, and a gem now and then, until they are mined out", function()
		local tools = Mining.new(7)
		local with = levels(3, 8)
		local meteor = Strikes.newMeteor("prism_ore")
		local ore, gems = 0, 0
		for i = 1, METEOR.hits + 3 do
			local hit = Strikes.hitMeteor(meteor, tools, i, with)
			if hit.kind == "Ore" then
				expect(hit.item).toBe("prism_ore")
				expect(hit.count).toBe(Upgrades.orePerHit(with) * METEOR.oreMultiplier)
				ore += 1
			elseif hit.kind == "Gem" then
				expect(Lookup.items[hit.item].kind).toBe("gem")
				gems += 1
			end
		end
		expect(gems).toBe(METEOR.hits // METEOR.gemEvery)
		expect(ore + gems).toBe(METEOR.hits)
		expect(Strikes.isMinedOut(meteor)).toBe(true)
	end)

	it("wait for the pickaxe and for room in the backpack", function()
		local tools = Mining.new(1)
		local meteor = Strikes.newMeteor("sunstone_ore")
		expect(Strikes.hitMeteor(meteor, tools, 0, levels(1, 1)).kind).toBe("Ore")
		expect(Strikes.hitMeteor(meteor, tools, 0.1, levels(1, 1)).kind).toBe("TooSoon")
		tools.bag.sunstone_ore = Upgrades.slots(levels(1, 1))
		expect(Strikes.hitMeteor(meteor, tools, 1, levels(1, 1)).kind).toBe("BagFull")
		expect(meteor.hits).toBe(1)
	end)

	it("land on free cells only, apart from each other", function()
		local taken: { [string]: boolean } = {}
		for x = 0, 23 do
			for z = 0, 11 do
				taken[`{x},{z}`] = true
			end
		end
		local function isFree(x: number, z: number): boolean
			return not taken[`{x},{z}`]
		end
		local spots = Strikes.spots(4, 1, 6, isFree)
		expect(#spots).toBe(6)
		for i, spot in spots do
			for dx = 0, 1 do
				for dz = 0, 1 do
					expect(isFree(spot.x + dx, spot.z + dz)).toBe(true)
				end
			end
			for j = i + 1, #spots do
				local other = spots[j]
				local apart = math.abs(other.x - spot.x) > 2 or math.abs(other.z - spot.z) > 2
				expect(apart).toBe(true)
			end
		end
		expect(Strikes.spots(4, 1, 6, isFree)).toEqual(spots)
	end)

	it("don't hang over the edge of what is free, on any side", function()
		-- Free only from 8 to 15, both ways.
		local function isFree(x: number, z: number): boolean
			return x >= 8 and x <= 15 and z >= 8 and z <= 15
		end
		local landed = 0
		for seed = 1, 60 do
			for _, spot in Strikes.spots(seed, 1, 2, isFree) do
				landed += 1
				expect(isFree(spot.x, spot.z)).toBe(true)
				expect(isFree(spot.x + 1, spot.z + 1)).toBe(true)
			end
		end
		expect(landed > 60).toBe(true)
	end)

	it("don't land anywhere on a full floor", function()
		expect(Strikes.spots(1, 1, 3, function()
			return false
		end)).toEqual({})
	end)

	it("give each layer's own ore", function()
		expect(Strikes.oreOf(1)).toBe("sunstone_ore")
		expect(Strikes.oreOf(2)).toBe("sporeglass_ore")
		expect(Strikes.oreOf(5)).toBe("voltite_ore")
		expect(Strikes.oreOf(6)).toBe("stardust")
		expect(Strikes.oreOf(99)).toBe(nil)
	end)
end)

describe("the Giant Geode", function()
	it("needs more hits with more players in the server", function()
		expect(Strikes.newGeode(0).needed).toBe(GEODE.leastHits)
		expect(Strikes.newGeode(1).needed).toBe(math.max(GEODE.leastHits, GEODE.hitsPerPlayer))
		expect(Strikes.newGeode(6).needed).toBe(GEODE.hitsPerPlayer * 6)
	end)

	it("cracks when everyone's hits fill the meter, and remembers who helped", function()
		local geode = Strikes.newGeode(2)
		local a, b = Mining.new(1), Mining.new(2)
		local cracked = false
		local now = 0
		while not cracked do
			now += 1
			local _, crackedA = Strikes.hitGeode(geode, 10, a, now)
			local _, crackedB = Strikes.hitGeode(geode, 20, b, now)
			cracked = crackedA or crackedB
		end
		expect(geode.hits).toBe(geode.needed)
		expect(geode.takers[10] + geode.takers[20]).toBe(geode.needed)
		-- Nothing counts after it cracks.
		expect((Strikes.hitGeode(geode, 30, Mining.new(3), now + 5))).toBe(false)
	end)

	it("counts its crew: everyone who has hit it, once each", function()
		local geode = Strikes.newGeode(3)
		expect(Strikes.crew(geode)).toBe(0)
		local a, b = Mining.new(1), Mining.new(2)
		Strikes.hitGeode(geode, 10, a, 0)
		Strikes.hitGeode(geode, 10, a, 5)
		expect(Strikes.crew(geode)).toBe(1)
		Strikes.hitGeode(geode, -2, b, 5)
		expect(Strikes.crew(geode)).toBe(2)
	end)

	it("keeps each hitter once, where they last stood, and only the latest few", function()
		local hitters: { Strikes.Hitter } = {}
		Strikes.noteHitter(hitters, 10, 1.4, 2.6, -3.5)
		Strikes.noteHitter(hitters, 20, 0, 0, 0)
		Strikes.noteHitter(hitters, 10, 5.2, 0, 0)
		expect(#hitters).toBe(2)
		expect(hitters[1].user).toBe(20)
		expect(hitters[2].user).toBe(10)
		expect(hitters[2].x).toBe(5)
		for user = 100, 100 + Strikes.MOST_HITTERS do
			Strikes.noteHitter(hitters, user, 0, 0, 0)
		end
		expect(#hitters).toBe(Strikes.MOST_HITTERS)
		expect(hitters[#hitters].user).toBe(100 + Strikes.MOST_HITTERS)
		expect(hitters[1].user).toBe(101)
	end)

	it("counts a player's hits no faster than their pickaxe swings", function()
		local geode = Strikes.newGeode(1)
		local tools = Mining.new(1)
		expect((Strikes.hitGeode(geode, 1, tools, 0))).toBe(true)
		expect((Strikes.hitGeode(geode, 1, tools, 0.1))).toBe(false)
		expect(geode.hits).toBe(1)
	end)

	it("pays everyone who hit it in gems", function()
		local gems = Strikes.prize(Mining.new(5))
		expect(#gems).toBe(GEODE.gems)
		for _, gem in gems do
			expect(Lookup.items[gem].kind).toBe("gem")
		end
	end)
end)

describe("the Giant Geode's stages", function()
	it("start whole and change at a third and two thirds of the meter", function()
		expect(GEODE.stages).toBe(3)
		for _, needed in { 40, 80, 120, 200 } do
			expect(Strikes.geodeStage(0, needed)).toBe(1)
			expect(Strikes.geodeStage(math.ceil(needed / 3) - 1, needed)).toBe(1)
			expect(Strikes.geodeStage(math.ceil(needed / 3), needed)).toBe(2)
			expect(Strikes.geodeStage(math.ceil(needed * 2 / 3) - 1, needed)).toBe(2)
			expect(Strikes.geodeStage(math.ceil(needed * 2 / 3), needed)).toBe(3)
			expect(Strikes.geodeStage(needed, needed)).toBe(3)
		end
	end)

	it("never goes back or past the last", function()
		local last = 1
		for hits = 0, 130 do
			local stage = Strikes.geodeStage(hits, 120)
			expect(stage >= last and stage <= GEODE.stages).toBe(true)
			last = stage
		end
		expect(Strikes.geodeStage(-5, 120)).toBe(1)
		expect(Strikes.geodeStage(500, 120)).toBe(3)
		expect(Strikes.geodeStage(0, 0)).toBe(3)
	end)

	it("break a meteor down the same way, one stage per share of its hits", function()
		local needed = Content.events.meteor.hits
		local seen: { [number]: boolean } = {}
		for hits = 0, needed do
			seen[Strikes.stageOf(hits, needed, 3)] = true
		end
		expect(seen[1] and seen[2] and seen[3]).toBe(true)
		expect(Strikes.stageOf(needed - 1, needed, 3)).toBe(3)
		expect(Strikes.stageOf(0, needed, 3)).toBe(1)
	end)
end)
