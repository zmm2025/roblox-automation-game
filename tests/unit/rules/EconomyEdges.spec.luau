--!strict
-- The edges of prices, upgrades, strikes and what a player sets and saves: each boundary, each early return, and the
-- bad input that a client or an old save can bring.

local Content = require("../../../src/shared/content/Content")
local Mining = require("../../../src/shared/rules/Mining")
local Prices = require("../../../src/shared/rules/Prices")
local Progress = require("../../../src/shared/rules/Progress")
local Round = require("../../../src/shared/util/Round")
local SavedLayout = require("../../../src/shared/rules/SavedLayout")
local Settings = require("../../../src/shared/rules/Settings")
local Strikes = require("../../../src/shared/rules/Strikes")
local Upgrades = require("../../../src/shared/rules/Upgrades")
local Volumes = require("../../../src/shared/rules/Volumes")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function pack(...: any): { any }
	return { ... }
end

-- A list of anything, which a table literal of mixed types can't be.
local function list(...: any): { any }
	return { ... }
end

describe("Round", function()
	it("leaves a price under 1,000 as it is", function()
		expect(Round.price(0)).toBe(0)
		expect(Round.price(999)).toBe(999)
	end)

	it("keeps two figures from 1,000, rounding half up", function()
		expect(Round.price(1_000)).toBe(1_000)
		expect(Round.price(1_049)).toBe(1_000)
		expect(Round.price(1_050)).toBe(1_100)
		expect(Round.price(9_949)).toBe(9_900)
		expect(Round.price(9_950)).toBe(10_000)
		expect(Round.price(99_500)).toBe(100_000)
	end)

	it("rounds down to two figures for what is paid out", function()
		expect(Round.down(999)).toBe(999)
		expect(Round.down(1_099)).toBe(1_000)
		expect(Round.down(9_999)).toBe(9_900)
		expect(Round.down(81_100_050)).toBe(81_000_000)
		expect(Round.isRound(Round.down(299_999_999))).toBe(true)
	end)

	it("is round once rounded", function()
		for _, amount in { 999, 1_000, 1_049, 1_050, 65_100, 9_950, 1_155_000, 299_999_999 } do
			expect(Round.isRound(Round.price(amount))).toBe(true)
		end
		expect(Round.isRound(1_150)).toBe(false)
	end)
end)

describe("Prices", function()
	it("refuses a building that isn't in the game", function()
		expect(function()
			Prices.place("nothing", 1, 0)
		end).toThrow("no building called nothing")
	end)

	it("refuses a layer with no price, below the first or past the last", function()
		expect(function()
			Prices.place("drill", 0, 0)
		end).toThrow("no price on layer 0")
		expect(function()
			Prices.place("drill", #Content.floors + 1, 0)
		end).toThrow("no price on layer")
	end)

	it("prices a building with one cost the same on any floor", function()
		expect(Prices.place("belt", 99, 0)).toBe(0)
		expect(Prices.place("generator", 1, 0)).toBe(Prices.place("generator", 6, 9))
	end)

	it("upgrades only from Mk 2 to the last", function()
		expect(function()
			Prices.upgrade("drill", 1, 1)
		end).toThrow("can't be upgraded to tier 1")
		expect(function()
			Prices.upgrade("drill", 1, 4)
		end).toThrow("can't be upgraded to tier 4")
		expect(function()
			Prices.upgrade("cash_portal", 1, 2)
		end).toThrow("can't be upgraded")
		expect(Prices.upgrade("drill", 1, 2)).toBe(30)
		expect(Prices.upgrade("drill", 1, 3)).toBe(100)
	end)

	it("counts no upgrades at Mk 1, and every one below the Mk", function()
		expect(Prices.upgrades("drill", 1, 1)).toBe(0)
		expect(Prices.upgrades("drill", 1, 3)).toBe(130)
		expect(Prices.upgrades("belt", 1, 3)).toBe(0)
	end)

	it("pays back the price of the last drill, and the first for the only one", function()
		expect(Prices.refund("drill", 1, 1)).toBe(10)
		expect(Prices.refund("drill", 1, 0)).toBe(10)
		expect(Prices.refund("drill", 1, 3, 2)).toBe(Prices.place("drill", 1, 2) + 30)
	end)

	it("pays back what placing them all cost", function()
		local drills: { Prices.Building } = {
			{ typeId = "drill", floor = 1, tier = 2 },
			{ typeId = "drill", floor = 1, tier = nil },
			{ typeId = "drill", floor = 2, tier = 3 },
		}
		local paid = Prices.placeAll(drills, {})
		expect(Prices.refundAll(drills, Prices.count(drills))).toBe(paid)
		expect(Prices.placeAll({}, {})).toBe(0)
	end)

	it("counts none of a building that isn't there", function()
		expect(Prices.owned({}, "drill", 1)).toBe(0)
		expect(Prices.owned({ drill = { [2] = 3 } }, "drill", 1)).toBe(0)
	end)

	it("charges nothing to move within a floor, and the difference to move between them", function()
		local drill = { typeId = "drill", floor = 1 }
		local owned = Prices.count({ drill })
		expect(Prices.move(drill, 1, owned)).toBe(0)
		expect(Prices.move(drill, 2, owned)).toBe(Prices.place("drill", 2, 0) - Prices.place("drill", 1, 0))
		-- Moving up pays back.
		local deep = { typeId = "drill", floor = 2 }
		expect(Prices.move(deep, 1, Prices.count({ deep })) < 0).toBe(true)
	end)

	it("can afford exactly the price, and not a dollar more", function()
		expect(Prices.canAfford(100, 100)).toBe(true)
		expect(Prices.canAfford(99, 100)).toBe(false)
		expect(Prices.canAfford(0, 0)).toBe(true)
	end)
end)

describe("Upgrades", function()
	local function funds(cash: number, sparks: number?): Upgrades.Funds
		return { cash = cash, sparks = sparks or 0 }
	end

	it("refuses to tell what an upgrade that isn't in the game gives", function()
		expect(function()
			Upgrades.current(Upgrades.new(), "nothing")
		end).toThrow("no upgrade called nothing")
	end)

	it("has no price for an upgrade that isn't in the game, so none can be bought", function()
		local levels, progress = Upgrades.new(), Progress.new()
		expect(Upgrades.price(levels, "nothing")).toBe(nil)
		expect(Upgrades.isOnSale(levels, "nothing", progress)).toBe(false)
		expect(Upgrades.canBuy(levels, "nothing", funds(1e12, 1e12), progress)).toBe(false)
		expect(pack(Upgrades.maxBuy(levels, "nothing", funds(1e12), progress, 500))).toEqual(list(0, 0, nil))
	end)

	it("has no next level at the top, and won't go past it", function()
		local levels = Upgrades.new()
		levels.belt_speed = 3
		expect(Upgrades.next(levels, "belt_speed")).toBe(nil)
		expect(Upgrades.price(levels, "belt_speed")).toBe(nil)
		expect(function()
			Upgrades.raise(levels, "belt_speed")
		end).toThrow("no next level")
		expect(levels.belt_speed).toBe(3)
	end)

	it("counts a level that was never saved as the first", function()
		expect(Upgrades.orePerHit({})).toBe(1)
		expect(Upgrades.next({}, "pickaxe_power")).toBe(Content.upgrades.pickaxe_power[2])
	end)

	it("can't buy a locked level before a quest puts it on sale, with any amount", function()
		local levels, progress = Upgrades.new(), Progress.new()
		expect(Upgrades.canBuy(levels, "pickaxe_power", funds(1e12), progress)).toBe(false)
		progress.tracks.pickaxe_power = 2
		expect(Upgrades.canBuy(levels, "pickaxe_power", funds(50), progress)).toBe(true)
		expect(Upgrades.canBuy(levels, "pickaxe_power", funds(49), progress)).toBe(false)
	end)

	it("can't buy a level that only a quest gives", function()
		local levels, progress = Upgrades.new(), Progress.new()
		expect(Upgrades.price(levels, "bigger_bag")).toBe(nil)
		expect(pack(Upgrades.maxBuy(levels, "bigger_bag", funds(1e12), progress, 500))).toEqual(list(0, 0, nil))
	end)

	it("pays in Sparks for the Offline Vault, never in cash", function()
		local levels, progress = Upgrades.new(), Progress.new()
		expect(Upgrades.canBuy(levels, "offline_vault", funds(1e12, 49), progress)).toBe(false)
		expect(Upgrades.canBuy(levels, "offline_vault", funds(0, 50), progress)).toBe(true)
	end)

	describe("maxBuy", function()
		local function onSale(): Progress.State
			local progress = Progress.new()
			progress.tracks.core_boost = 1_000
			return progress
		end

		-- What pressing Max buys of Core Boost with this much cash.
		local function buys(cash: number, most: number?): { any }
			return pack(Upgrades.maxBuy(Upgrades.new(), "core_boost", funds(cash), onSale(), most or 500))
		end

		it("buys nothing when asked for none", function()
			expect(buys(1e12, 0)).toEqual(list(0, 0, "cash"))
		end)

		it("buys exactly what the cash covers, one short of the next", function()
			local first = (Content.upgrades.core_boost[2].price :: Upgrades.Price).amount
			local second = (Content.upgrades.core_boost[3].price :: Upgrades.Price).amount
			expect(buys(first - 1)).toEqual(list(0, 0, "cash"))
			expect(buys(first)).toEqual(list(1, first, "cash"))
			expect(buys(first + second - 1)).toEqual(list(1, first, "cash"))
			expect(buys(first + second)).toEqual(list(2, first + second, "cash"))
		end)

		it("stops at the most asked for, and at the top", function()
			local progress = onSale()
			expect((Upgrades.maxBuy(Upgrades.new(), "core_boost", funds(1e12), progress, 3))).toBe(3)
			expect((Upgrades.maxBuy(Upgrades.new(), "core_boost", funds(1e12), progress, 1e6))).toBe(
				#Content.upgrades.core_boost - 1
			)
		end)

		it("doesn't change the levels it tries", function()
			local levels = Upgrades.new()
			Upgrades.maxBuy(levels, "core_boost", funds(1e12), onSale(), 10)
			expect(levels.core_boost).toBe(1)
		end)
	end)

	it("never lowers a level when a quest grants one, and ignores what isn't an upgrade", function()
		local levels = Upgrades.new()
		levels.bigger_bag = 5
		Upgrades.grant(levels, { kind = "upgrade", id = "bigger_bag", level = 2 })
		expect(levels.bigger_bag).toBe(5)
		Upgrades.grant(levels, { kind = "track", id = "bigger_bag", level = 8 })
		expect(levels.bigger_bag).toBe(5)
		Upgrades.grant(levels, { kind = "upgrade", id = "bigger_bag", level = 6 })
		expect(levels.bigger_bag).toBe(6)
	end)

	it("resets at a Recore only what cash buys", function()
		expect(Upgrades.resets("pickaxe_power")).toBe(true)
		expect(Upgrades.resets("core_boost")).toBe(true)
		expect(Upgrades.resets("offline_vault")).toBe(false)
	end)

	it("treats belts, and what shares their Mk, as lanes, and nothing else", function()
		for _, id in { "belt", "bridge", "splitter", "sorter", "lift", "tube_in", "tube_out" } do
			expect(Upgrades.isLane(id)).toBe(true)
		end
		for _, id in { "drill", "forge", "cash_portal", "generator", "nothing" } do
			expect(Upgrades.isLane(id)).toBe(false)
		end
	end)

	it("only raises lanes below Belt Speed's Mk", function()
		local levels = Upgrades.new()
		levels.belt_speed = 2
		local commands = Upgrades.beltCommands(levels, {
			{ id = 1, typeId = "belt", tier = 1 } :: any,
			{ id = 2, typeId = "belt", tier = 2 } :: any,
			{ id = 3, typeId = "lift", tier = 3 } :: any,
			{ id = 4, typeId = "drill", tier = 1 } :: any,
		})
		expect(commands).toEqual({ { kind = "SetTier", id = 1, tier = 2 } })
	end)
end)

describe("Strikes", function()
	local function levels(bag: number?): Upgrades.Levels
		return { pickaxe_power = 1, bigger_bag = bag or 8, offline_vault = 1 }
	end
	local METEOR = Content.events.meteor

	describe("meteors", function()
		it("need the usual hits unless told", function()
			expect(Strikes.newMeteor("sunstone_ore").needed).toBe(METEOR.hits)
			expect(Strikes.newMeteor("sunstone_ore", 3).needed).toBe(3)
		end)

		it("are mined out at exactly their hits, and give nothing after", function()
			local meteor = Strikes.newMeteor("sunstone_ore", 2)
			local tools = Mining.new(1)
			expect(Strikes.hitMeteor(meteor, tools, 1, levels()).kind).toBe("Ore")
			expect(Strikes.isMinedOut(meteor)).toBe(false)
			Strikes.hitMeteor(meteor, tools, 2, levels())
			expect(Strikes.isMinedOut(meteor)).toBe(true)
			expect(Strikes.hitMeteor(meteor, tools, 3, levels()).kind).toBe("TooSoon")
			expect(meteor.hits).toBe(2)
		end)

		it("don't count a hit that finds the backpack full", function()
			local meteor = Strikes.newMeteor("sunstone_ore")
			local tools = Mining.new(1)
			tools.bag = { prism_ore = Upgrades.slots(levels(1)) }
			expect(Strikes.hitMeteor(meteor, tools, 1, levels(1)).kind).toBe("BagFull")
			expect(meteor.hits).toBe(0)
		end)

		it("give a gem on every so many hits, and ore on the rest", function()
			local meteor = Strikes.newMeteor("sunstone_ore", 100)
			local tools = Mining.new(1)
			for hit = 1, 2 * METEOR.gemEvery do
				local result = Strikes.hitMeteor(meteor, tools, hit, levels())
				expect(result.kind).toBe(if hit % METEOR.gemEvery == 0 then "Gem" else "Ore")
			end
		end)
	end)

	describe("oreOf", function()
		it("is each layer's first plain ore", function()
			expect(Strikes.oreOf(1)).toBe("sunstone_ore")
			expect(Strikes.oreOf(2)).toBe("sporeglass_ore")
		end)

		it("falls back to a mixed vein's ore on a layer that only has those", function()
			expect(Strikes.oreOf(5)).toBe("voltite_ore")
		end)

		it("is nil for a layer that isn't in the game", function()
			expect(Strikes.oreOf(0)).toBe(nil)
			expect(Strikes.oreOf(#Content.floors + 1)).toBe(nil)
		end)
	end)

	describe("spots", function()
		it("finds none when none are wanted or none are free", function()
			expect(Strikes.spots(1, 1, 0, function()
				return true
			end)).toEqual({})
			expect(Strikes.spots(1, 1, 5, function()
				return false
			end)).toEqual({})
		end)

		it("keeps spots apart and on the floor", function()
			local found = Strikes.spots(4, 2, 6, function()
				return true
			end)
			expect(#found > 1).toBe(true)
			for index, spot in found do
				expect(spot.x >= 0 and spot.z >= 0 and spot.x <= 22 and spot.z <= 22).toBe(true)
				for other = index + 1, #found do
					local apart = math.abs(found[other].x - spot.x) > 2 or math.abs(found[other].z - spot.z) > 2
					expect(apart).toBe(true)
				end
			end
		end)
	end)

	describe("the Giant Geode", function()
		local GEODE = Content.events.giantGeode

		it("needs at least the least hits, even for nobody", function()
			expect(Strikes.newGeode(0).needed).toBe(GEODE.leastHits)
			expect(Strikes.newGeode(10).needed).toBe(10 * GEODE.hitsPerPlayer)
		end)

		it("cracks on exactly the hit it needs, and counts nothing after", function()
			local geode = Strikes.newGeode(0)
			geode.needed = 2
			expect(pack(Strikes.hitGeode(geode, 7, Mining.new(1), 1))).toEqual({ true, false })
			expect(pack(Strikes.hitGeode(geode, 8, Mining.new(2), 1))).toEqual({ true, true })
			expect(pack(Strikes.hitGeode(geode, 8, Mining.new(3), 5))).toEqual({ false, false })
			expect(geode.hits).toBe(2)
			expect(Strikes.crew(geode)).toBe(2)
		end)

		it("doesn't count a swing that is too soon", function()
			local geode, tools = Strikes.newGeode(1), Mining.new(1)
			Strikes.hitGeode(geode, 7, tools, 1)
			expect(pack(Strikes.hitGeode(geode, 7, tools, 1.1))).toEqual({ false, false })
			expect(geode.takers[7]).toBe(1)
		end)

		it("gives each its gems", function()
			expect(#Strikes.prize(Mining.new(1))).toBe(GEODE.gems)
		end)
	end)

	describe("stageOf", function()
		it("is the first stage at no hits, the last at the hits needed, and stays in between", function()
			expect(Strikes.stageOf(0, 9, 3)).toBe(1)
			expect(Strikes.stageOf(2, 9, 3)).toBe(1)
			expect(Strikes.stageOf(3, 9, 3)).toBe(2)
			expect(Strikes.stageOf(9, 9, 3)).toBe(3)
			expect(Strikes.stageOf(50, 9, 3)).toBe(3)
			expect(Strikes.stageOf(-4, 9, 3)).toBe(1)
		end)

		it("is the last stage when nothing is needed", function()
			expect(Strikes.stageOf(0, 0, 3)).toBe(3)
		end)
	end)

	describe("noteHitter", function()
		it("keeps one entry for each player, the latest, in whole studs", function()
			local hitters: { Strikes.Hitter } = {}
			Strikes.noteHitter(hitters, 1, 0.4, 0, 0)
			Strikes.noteHitter(hitters, 2, 0, 0, 0)
			Strikes.noteHitter(hitters, 1, 5.6, 2.5, -1.2)
			expect(hitters).toEqual({ { user = 2, x = 0, y = 0, z = 0 }, { user = 1, x = 6, y = 3, z = -1 } })
		end)

		it("drops the earliest past the most", function()
			local hitters: { Strikes.Hitter } = {}
			for user = 1, Strikes.MOST_HITTERS + 2 do
				Strikes.noteHitter(hitters, user, 0, 0, 0)
			end
			expect(#hitters).toBe(Strikes.MOST_HITTERS)
			expect(hitters[1].user).toBe(3)
		end)
	end)
end)

describe("Settings", function()
	it("refuses a config that isn't a whole number", function()
		for _, config in { 0.5, -0.5, 0 / 0, math.huge, -math.huge } do
			expect(Settings.isValid("sorter", config)).toBe(false)
			expect(Settings.isValid("tube_in", config)).toBe(false)
		end
		expect(Settings.isValid("sorter", "1" :: any)).toBe(false)
		expect(Settings.isValid("nothing", 0)).toBe(false)
	end)

	it("takes every channel and 0, and nothing either side", function()
		expect(Settings.isValid("tube_out", -1)).toBe(false)
		expect(Settings.isValid("tube_out", 0)).toBe(true)
		expect(Settings.isValid("tube_out", Settings.CHANNELS)).toBe(true)
		expect(Settings.isValid("tube_out", Settings.CHANNELS + 1)).toBe(false)
	end)

	it("takes every item's filter and no other number", function()
		expect(Settings.isValid("sorter", #Content.items)).toBe(true)
		expect(Settings.isValid("sorter", #Content.items + 1)).toBe(false)
		expect(Settings.isValid("sorter", -1)).toBe(false)
		expect(Settings.isValid("drill", Settings.ANY_VARIANT)).toBe(false)
	end)

	it("reads a channel out of range as the first", function()
		expect(Settings.channel(0)).toBe(1)
		expect(Settings.channel(Settings.CHANNELS)).toBe(Settings.CHANNELS)
		expect(Settings.channel(Settings.CHANNELS + 1)).toBe(1)
	end)

	it("filters nothing for no filter, or one past the items", function()
		expect(Settings.filterId(Settings.NO_FILTER)).toBe(nil)
		expect(Settings.filterId(#Content.items + 1)).toBe(nil)
		expect(Settings.filterConfig("")).toBe(nil)
	end)

	it("offers nothing above the first layer, and everything at the bottom", function()
		expect(Settings.filterChoices(0)).toEqual({})
		expect(#Settings.filterChoices(#Content.floors)).toBe(#Content.items)
		expect(#Settings.filterChoices(99)).toBe(#Content.items)
	end)
end)

describe("Volumes", function()
	it("rounds steps to the nearest, and clamps the ends", function()
		local function music(value: any): number
			return Volumes.clean({ music = value }).music
		end
		expect(music(0.49)).toBe(0)
		expect(music(0.5)).toBe(1)
		expect(music(-0.4)).toBe(0)
		expect(music(10.4)).toBe(10)
		expect(music(10.5)).toBe(10)
		expect(music(math.huge)).toBe(Volumes.STEPS)
		expect(music(-math.huge)).toBe(0)
	end)

	it("clamps Visual FX to its levels", function()
		local function fx(value: any): number
			return Volumes.clean({ visualFx = value }).visualFx
		end
		expect(fx(0)).toBe(1)
		expect(fx(3.6)).toBe(Volumes.FX_LEVELS)
		expect(fx(math.huge)).toBe(Volumes.FX_LEVELS)
		expect(fx(0 / 0)).toBe(1)
		expect(fx("2")).toBe(1)
	end)

	it("makes defaults out of something that isn't a table", function()
		for _, raw in { nil, "loud", 5, true } :: { any } do
			expect(Volumes.equal(Volumes.clean(raw), Volumes.new())).toBe(true)
		end
	end)

	it("is silent at step 0 without being muted", function()
		local volumes = Volumes.new()
		volumes.effects = 0
		expect(Volumes.level(volumes, "effects")).toBe(0)
		expect(Volumes.level(volumes, "music") > 0).toBe(true)
	end)

	it("tells two settings apart by any one of their fields", function()
		for _, field in { "music", "effects", "machines", "muted", "visualFx", "hideOthers" } do
			local changed: any = Volumes.new()
			changed[field] = if type(changed[field]) == "boolean" then not changed[field] else changed[field] + 1
			expect(Volumes.equal(Volumes.new(), changed)).toBe(false)
		end
	end)
end)

describe("SavedLayout", function()
	it("leaves out a building at an endless place or with a Mk that isn't a number", function()
		local layout = SavedLayout.unpack({
			{
				{ "belt", math.huge, 1, 0, 1 },
				{ "belt", 1, 0 / 0, 0, 1 },
				{ "belt", 1, 1, 0, "2" },
				{ "belt", 1, 1, 0, 0 },
				{ "belt", 1, 1, 0.5, 1 },
				{ 3, 1, 1, 0, 1 },
			},
		})
		expect(layout).toEqual({})
	end)

	it("keeps a Mk for a building that has left the game, and lowers one past the last", function()
		local layout = SavedLayout.unpack({ { { "old_thing", 1, 1, 0, 7 }, { "drill", 2, 2, 0, 9 } } })
		expect(layout[1].tier).toBe(7)
		expect(layout[2].tier).toBe(#Content.buildings[2].tiers)
	end)

	it("drops a setting that makes no sense, and counts only 1 as paused", function()
		local layout = SavedLayout.unpack({
			{
				{ "sorter", 1, 1, 0, 1, "nothing" },
				{ "sorter", 2, 1, 0, 1, 0.5 },
				{ "forge", 4, 4, 0, 1, 0, 2 },
				{ "forge", 8, 4, 0, 1, 0, 1 },
			},
		})
		expect(layout[1].filter).toBe(nil)
		expect(layout[2].config).toBe(nil)
		expect(layout[3].paused).toBe(nil)
		expect(layout[4].paused).toBe(true)
		expect(layout[4].config).toBe(nil)
	end)

	it("packs a floor with nothing on it as an empty list", function()
		local floors = SavedLayout.pack({ { typeId = "belt", floor = 3, x = 1, z = 1, rot = 0, tier = 1 } })
		expect(floors).toEqual({ {}, {}, { list("belt", 1, 1, 0, 1) } })
		expect(SavedLayout.pack({})).toEqual({})
	end)

	it("packs a paused building with no setting as 0, then 1, and back", function()
		local entry = { typeId = "forge", floor = 1, x = 2, z = 2, rot = 1, tier = 2, paused = true }
		local floors = SavedLayout.pack({ entry })
		expect(floors[1][1]).toEqual(list("forge", 2, 2, 1, 2, 0, 1))
		expect(SavedLayout.unpack(floors)).toEqual({ entry })
	end)
end)
