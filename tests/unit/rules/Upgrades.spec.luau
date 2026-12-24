--!strict

local Content = require("../../../src/shared/content/Content")
local Progress = require("../../../src/shared/rules/Progress")
local Sim = require("../../../src/shared/sim/Sim")
local Strings = require("../../../src/shared/content/Strings")
local Tracks = require("../../../src/shared/content/Upgrades")
local Types = require("../../../src/shared/sim/Types")
local Upgrades = require("../../../src/shared/rules/Upgrades")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- A player that quests have put everything on sale for.
local function allOnSale(): Progress.State
	local progress = Progress.new()
	for id, track in Tracks do
		progress.tracks[id] = #track
	end
	return progress
end

describe("a new player", function()
	it("has the first level of everything", function()
		local levels = Upgrades.new()
		expect(Upgrades.orePerHit(levels)).toBe(1)
		expect(Upgrades.slots(levels)).toBe(10)
		local permille, hours = Upgrades.vault(levels)
		expect(permille).toBe(500)
		expect(hours).toBe(8)
		expect(Upgrades.salePermille(levels)).toBe(1_000)
		expect(Upgrades.placeTier(levels, "belt")).toBe(1)
	end)

	it("has the first level of one that was added after they last played", function()
		expect(Upgrades.slots({})).toBe(10)
		expect(Upgrades.price({}, "pickaxe_power")).toEqual({ currency = "cash", amount = 50 })
	end)
end)

describe("buying", function()
	it("goes up one level at a time, to the top", function()
		local progress = allOnSale()
		for id, track in Tracks do
			local levels = Upgrades.new()
			for level = 2, #track do
				expect(Upgrades.price(levels, id)).toEqual(track[level].price)
				Upgrades.raise(levels, id)
				expect(Upgrades.current(levels, id)).toBe(track[level])
			end
			expect(Upgrades.next(levels, id)).toBe(nil)
			expect(Upgrades.price(levels, id)).toBe(nil)
			expect(Upgrades.canBuy(levels, id, { cash = 1e12, sparks = 1e9 }, progress)).toBe(false)
			expect(function()
				Upgrades.raise(levels, id)
			end).toThrow("no next level")
		end
	end)

	it("needs enough of the right currency", function()
		local progress = allOnSale()
		local function canBuy(id: string, cash: number, sparks: number): boolean
			return Upgrades.canBuy(Upgrades.new(), id, { cash = cash, sparks = sparks }, progress)
		end
		expect(canBuy("pickaxe_power", 49, 1_000)).toBe(false)
		expect(canBuy("pickaxe_power", 50, 0)).toBe(true)
		expect(canBuy("offline_vault", 1e9, 49)).toBe(false)
		expect(canBuy("offline_vault", 0, 50)).toBe(true)
		expect(canBuy("nonsense", 1e9, 1e9)).toBe(false)
	end)

	it("isn't possible for a level that a quest gives", function()
		local rich = { cash = 1e9, sparks = 1e9 }
		expect(Upgrades.canBuy(Upgrades.new(), "bigger_bag", rich, allOnSale())).toBe(false)
	end)

	it("waits for the quest that puts it on sale", function()
		local rich = { cash = 1e9, sparks = 1e9 }
		local progress = Progress.new()
		local levels = Upgrades.new()
		for _, id in { "pickaxe_power", "core_boost", "belt_speed" } do
			expect(Upgrades.canBuy(levels, id, rich, progress)).toBe(false)
		end
		-- No quest has a say in this one.
		expect(Upgrades.canBuy(levels, "offline_vault", rich, progress)).toBe(true)

		progress.tracks = { pickaxe_power = 5, belt_speed = 2 }
		expect(Upgrades.canBuy(levels, "pickaxe_power", rich, progress)).toBe(true)
		expect(Upgrades.canBuy(levels, "core_boost", rich, progress)).toBe(false)
		expect(Upgrades.canBuy(levels, "belt_speed", rich, progress)).toBe(true)
		-- The quest only put one level of this on sale.
		levels.belt_speed = 2
		expect(Upgrades.isOnSale(levels, "belt_speed", progress)).toBe(false)
		progress.tracks.belt_speed = 3
		expect(Upgrades.isOnSale(levels, "belt_speed", progress)).toBe(true)
	end)
end)

describe("grant", function()
	it("gives what a quest unlocks", function()
		local levels = Upgrades.new()
		Upgrades.grant(levels, { kind = "upgrade", id = "bigger_bag", level = 2 })
		expect(Upgrades.slots(levels)).toBe(20)
	end)

	it("never lowers a level, and ignores everything else", function()
		local levels = Upgrades.new()
		levels.bigger_bag = 3
		Upgrades.grant(levels, { kind = "upgrade", id = "bigger_bag", level = 2 })
		Upgrades.grant(levels, { kind = "building", id = "drill" })
		expect(levels.bigger_bag).toBe(3)
	end)
end)

describe("the shop", function()
	it("says what each level gives", function()
		local text = Strings.shop.tracks
		for level, stats in Tracks.pickaxe_power do
			expect(text.pickaxe[level]).toBe(`{stats.orePerHit} ore per hit`)
		end
		for level, stats in Tracks.bigger_bag do
			expect((string.gsub(text.backpack[level], ",", ""))).toBe(`Holds {stats.slots} items`)
		end
		for level, stats in Tracks.offline_vault do
			local rate = (stats.offlineRatePermille :: number) // 10
			expect(text.offlineVault[level]).toBe(`{rate}% cash, up to {stats.offlineCapHours}h away`)
		end
	end)
end)

describe("Core Boost", function()
	it("adds a tenth of the normal price at each level", function()
		local levels = Upgrades.new()
		for bought = 1, #Tracks.core_boost - 1 do
			Upgrades.raise(levels, "core_boost")
			expect(Upgrades.salePermille(levels)).toBe(1_000 + 100 * bought)
		end
	end)

	-- Rounded to two significant figures, a level can cost the same as the one before, but never less.
	it("never costs less than the level before", function()
		local last = 0
		for level = 2, #Tracks.core_boost do
			local price = assert(Tracks.core_boost[level].price).amount
			expect(price >= last).toBe(true)
			last = price
		end
	end)
end)

describe("Belt Speed", function()
	local lanes = { "belt", "bridge", "splitter", "sorter", "lift", "tube_in", "tube_out" }

	local function buildings(world: Sim.World): { Types.BuildingInfo }
		local list = {}
		world:forEachBuilding(1, function(building)
			table.insert(list, building)
		end)
		return list
	end

	it("decides the tier of every kind of lane, and of nothing else", function()
		for level, stats in Tracks.belt_speed do
			for _, id in lanes do
				expect(Upgrades.placeTier({ belt_speed = level }, id)).toBe(stats.beltTier)
			end
			expect(Upgrades.placeTier({ belt_speed = level }, "drill")).toBe(1)
			expect(Upgrades.placeTier({ belt_speed = level }, "forge")).toBe(1)
		end
		expect(Upgrades.isLane("nonsense")).toBe(false)
	end)

	it("has every tier of belt there is", function()
		for _, def in Content.buildings do
			if Upgrades.isLane(def.id) then
				expect(Tracks.belt_speed[#Tracks.belt_speed].beltTier).toBe(#def.tiers)
			end
		end
	end)

	it("upgrades the lanes already there", function()
		local world = Sim.new(Content)
		world:addPlot(1, 1)
		world:apply(1, { kind = "UnlockFloor", floor = 2 })
		for index, id in lanes do
			world:apply(1, { kind = "Place", typeId = id, floor = 1, x = 2 * index, z = 0, rot = 2, config = 0 })
		end
		world:apply(1, { kind = "Place", typeId = "belt", floor = 2, x = 12, z = 1, rot = 2, tier = 2 })
		world:apply(1, { kind = "Place", typeId = "forge", floor = 1, x = 15, z = 1, rot = 2 })
		world:step()
		expect(#buildings(world)).toBe(#lanes + 2)
		expect(Upgrades.beltCommands({ belt_speed = 1 }, buildings(world))).toEqual({})

		local levels = { belt_speed = 2 }
		local commands = Upgrades.beltCommands(levels, buildings(world))
		-- All but the Mk 2 belt, and the forge.
		expect(#commands).toBe(#lanes)
		for _, command in commands do
			world:apply(1, command)
		end
		world:step()
		for _, building in buildings(world) do
			expect(building.tier).toBe(if building.typeId == "forge" then 1 else 2)
		end
		expect(Upgrades.beltCommands(levels, buildings(world))).toEqual({})
	end)
end)

describe("resets", function()
	it("is true for what cash buys", function()
		expect(Upgrades.resets("core_boost")).toBe(true)
		expect(Upgrades.resets("belt_speed")).toBe(true)
		expect(Upgrades.resets("pickaxe_power")).toBe(true)
		expect(Upgrades.resets("bigger_bag")).toBe(true)
		expect(Upgrades.resets("offline_vault")).toBe(false)
	end)
end)

describe("Max", function()
	it("says how many levels the cash buys and what they cost in all", function()
		local levels = Upgrades.new()
		local progress = allOnSale()
		local track = Tracks.core_boost
		-- Exactly enough for the next three levels.
		local function cost(level: number): number
			return (track[level].price :: Upgrades.Price).amount
		end
		local cash = cost(2) + cost(3) + cost(4)
		local count, total, currency = Upgrades.maxBuy(levels, "core_boost", { cash = cash, sparks = 0 }, progress, 500)
		expect(count).toBe(3)
		expect(total).toBe(cash)
		expect(currency).toBe("cash")
		-- And buying them one by one gets the same.
		local bought = table.clone(levels)
		for _ = 1, count do
			Upgrades.raise(bought, "core_boost")
		end
		expect(bought.core_boost).toBe(4)
		expect(levels.core_boost).toBe(1)
	end)

	it("spends Sparks on what they buy, and only as many as there are", function()
		local track: { any } = Tracks.offline_vault
		local sparks = track[2].price.amount + track[3].price.amount
		local progress = allOnSale()
		local count, total, currency =
			Upgrades.maxBuy(Upgrades.new(), "offline_vault", { cash = 1e15, sparks = sparks }, progress, 500)
		expect(count).toBe(2)
		expect(total).toBe(sparks)
		expect(currency).toBe("sparks")
		count = Upgrades.maxBuy(Upgrades.new(), "offline_vault", { cash = 1e15, sparks = sparks - 1 }, progress, 500)
		expect(count).toBe(1)
	end)

	it("buys nothing when the next level costs too much, or isn't on sale", function()
		local count = Upgrades.maxBuy(Upgrades.new(), "core_boost", { cash = 0, sparks = 0 }, allOnSale(), 500)
		expect(count).toBe(0)
		count = Upgrades.maxBuy(Upgrades.new(), "core_boost", { cash = 1e15, sparks = 0 }, Progress.new(), 500)
		expect(count).toBe(0)
	end)

	it("stops at the most one press buys, and at the top level", function()
		local rich = { cash = 1e30, sparks = 1e9 }
		expect((Upgrades.maxBuy(Upgrades.new(), "core_boost", rich, allOnSale(), 5))).toBe(5)
		local count = Upgrades.maxBuy(Upgrades.new(), "core_boost", rich, allOnSale(), Upgrades.MOST_AT_ONCE)
		expect(count).toBe(#Tracks.core_boost - 1)
	end)
end)
