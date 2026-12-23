--!strict

local Content = require("../../../src/shared/content/Content")
local Progress = require("../../../src/shared/rules/Progress")
local Recore = require("../../../src/shared/rules/Recore")
local StarBeacon = require("../../../src/shared/content/StarBeacon")
local Upgrades = require("../../../src/shared/rules/Upgrades")
local Wallet = require("../../../src/shared/rules/Wallet")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local K = Content.tuning.recore.cash

describe("shardsFor", function()
	it("is ten times the cube root", function()
		expect(Recore.shardsFor(0)).toBe(0)
		expect(Recore.shardsFor(K)).toBe(10)
		expect(Recore.shardsFor(K * 3.375)).toBe(15)
		expect(Recore.shardsFor(K * 1_000)).toBe(100)
	end)

	it("gets every whole number right", function()
		for shards = 1, 400 do
			local needed = math.ceil(shards ^ 3 * K / 1_000)
			expect(Recore.shardsFor(needed)).toBe(shards)
			expect(Recore.shardsFor(needed - 1)).toBe(shards - 1)
		end
	end)
end)

describe("gain", function()
	it("leaves out the shards already paid", function()
		local wallet = Wallet.new()
		wallet.lifetime = K * 8
		wallet.shards = 15
		expect(Recore.gain(wallet)).toBe(5)
		wallet.shards = 30
		expect(Recore.gain(wallet)).toBe(0)
	end)
end)

describe("isOffered", function()
	it("keeps a new player from hearing of Recore until one is offered, and remembers it was after one", function()
		local progress = Progress.new()
		expect(Recore.isOffered(Recore.isAvailable(progress), progress.recores)).toBe(false)
		progress.deepest = 4
		expect(Recore.isOffered(Recore.isAvailable(progress), progress.recores)).toBe(false)
		progress.deepest = 5
		expect(Recore.isOffered(Recore.isAvailable(progress), progress.recores)).toBe(true)
		-- After one, the player is back on layer 1, and Recore stays in sight.
		progress.deepest, progress.recores = 1, 1
		expect(Recore.isAvailable(progress)).toBe(false)
		expect(Recore.isOffered(Recore.isAvailable(progress), progress.recores)).toBe(true)
	end)
end)

describe("apply", function()
	local function ready(): (Wallet.State, Progress.State, Upgrades.Levels)
		local wallet, progress, levels = Wallet.new(), Progress.new(), Upgrades.new()
		wallet.cash, wallet.lifetime, wallet.sparks, wallet.carry = 123, K, 45, 6
		progress.deepest = 5
		progress.buildings = { drill = true, forge = true }
		progress.tiers = { drill = 2 }
		progress.tracks = { core_boost = 16 }
		progress.codexLuck, progress.firstShiny = true, true
		levels.pickaxe_power, levels.bigger_bag, levels.offline_vault = 3, 4, 2
		levels.core_boost, levels.belt_speed = 9, 3
		return wallet, progress, levels
	end

	it("isn't available until layer 4 is done", function()
		local wallet, progress, levels = ready()
		for deepest = 1, 4 do
			progress.deepest = deepest
			expect(Recore.isAvailable(progress)).toBe(false)
		end
		expect(function()
			Recore.apply(wallet, progress, levels)
		end).toThrow("isn't available")
		progress.deepest = 5
		expect(Recore.isAvailable(progress)).toBe(true)
	end)

	it("resets cash, quests and what cash bought", function()
		local wallet, progress, levels = ready()
		expect(Recore.apply(wallet, progress, levels)).toBe(10)
		expect(wallet.cash).toBe(Content.tuning.startingCash)
		expect(wallet.carry).toBe(0)
		expect(progress.deepest).toBe(1)
		expect(progress.layers).toEqual({ { quest = 1, sold = 0 } })
		expect(levels.pickaxe_power).toBe(1)
		expect(levels.bigger_bag).toBe(1)
		expect(levels.core_boost).toBe(1)
		expect(levels.belt_speed).toBe(1)
	end)

	it("keeps Sparks, what they bought, unlocks and lifetime cash", function()
		local wallet, progress, levels = ready()
		Recore.apply(wallet, progress, levels)
		expect(wallet.sparks).toBe(45)
		expect(wallet.lifetime).toBe(K)
		expect(wallet.shards).toBe(10)
		expect(levels.offline_vault).toBe(2)
		expect(Progress.isUnlocked(progress, "drill", 2)).toBe(true)
		expect(Progress.isUnlocked(progress, "forge")).toBe(true)
		expect(Progress.isOnSale(progress, "core_boost", 2)).toBe(true)
		expect(progress.codexLuck).toBe(true)
		expect(progress.firstShiny).toBe(true)
	end)

	it("counts Recores, and remembers the layers that were done", function()
		local wallet, progress, levels = ready()
		expect(progress.cleared).toBe(0)
		Recore.apply(wallet, progress, levels)
		expect(progress.recores).toBe(1)
		expect(progress.cleared).toBe(4)
		-- Going no further the next time doesn't forget the first.
		progress.deepest = 4
		progress.layers = {}
		for layer = 1, 4 do
			progress.layers[layer] = { quest = #Content.quests[layer] + 1, sold = 0 }
		end
		Recore.apply(wallet, progress, levels)
		expect(progress.recores).toBe(2)
		expect(progress.cleared).toBe(4)
		progress.deepest = 6
		for layer = 1, 6 do
			progress.layers[layer] = { quest = if layer == 6 then 3 else #Content.quests[layer] + 1, sold = 0 }
		end
		Recore.apply(wallet, progress, levels)
		expect(progress.cleared).toBe(5)
	end)

	it("is available as soon as layer 4's last quest is done", function()
		local _, progress = ready()
		progress.deepest = 4
		progress.layers = {}
		for layer = 1, 4 do
			progress.layers[layer] = { quest = #Content.quests[layer] + 1, sold = 0 }
		end
		expect(Recore.isAvailable(progress)).toBe(true)
		progress.layers[4].quest = #Content.quests[4]
		expect(Recore.isAvailable(progress)).toBe(false)
	end)

	it("waits for layer 4's last quest to be claimed, and works while layer 5 waits to be opened", function()
		local wallet, progress, levels = ready()
		progress.recores = 1
		progress.deepest = 4
		progress.layers = {}
		for layer = 1, 4 do
			progress.layers[layer] = { quest = #Content.quests[layer] + 1, sold = 0 }
		end
		local last = #Content.quests[4]
		-- Met, but not claimed.
		progress.layers[4] = { quest = last, sold = 0, met = true }
		expect(Recore.isAvailable(progress)).toBe(false)
		Progress.claim(progress)
		expect(Progress.readyLayer(progress)).toBe(5)
		expect(Recore.isAvailable(progress)).toBe(true)
		Recore.apply(wallet, progress, levels)
		expect(progress.deepest).toBe(1)
		expect(progress.cleared).toBe(4)
		expect(Progress.readyLayer(progress)).toBe(nil)
		-- And the layers done before it ask for less.
		local full = Content.quests[1][1].goal.count
		local smaller = math.ceil(full * Content.tuning.recore.questPermille / 1000)
		expect(assert(Progress.active(progress)).goal.count).toBe(smaller)
	end)

	it("keeps the recipes and Hyper Veins that quests unlocked", function()
		local wallet, progress, levels = ready()
		progress.recipes = { assemble_charged_crown = true }
		progress.veinRate = 2
		Recore.apply(wallet, progress, levels)
		expect(progress.recipes).toEqual({ assemble_charged_crown = true })
		expect(progress.veinRate).toBe(2)
	end)

	it("raises the Star Beacon, once the finale has lit it", function()
		local wallet, progress, levels = ready()
		expect(Recore.beacon(progress)).toBe(nil)
		Recore.apply(wallet, progress, levels)
		expect(Recore.beacon(progress)).toBe(nil)
		progress.beacon = 1
		for tier = 2, #StarBeacon + 2 do
			progress.deepest = 5
			expect(Recore.beacon(progress)).toBe(StarBeacon[math.min(tier - 1, #StarBeacon)])
			Recore.apply(wallet, progress, levels)
			expect(Recore.beacon(progress)).toBe(StarBeacon[math.min(tier, #StarBeacon)])
		end
	end)

	it("makes every sale worth 5% more per shard", function()
		local wallet, progress, levels = ready()
		Recore.apply(wallet, progress, levels)
		local paid = Wallet.earn(wallet, { sunstone_ore = { none = 10 } })
		expect(paid).toBe(30)
	end)
end)
