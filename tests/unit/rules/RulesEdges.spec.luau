--!strict
-- The edges of the small rules modules: each boundary, each early return, and the bad input their callers can pass.

local Calm = require("../../../src/shared/rules/Calm")
local Codex = require("../../../src/shared/rules/Codex")
local CodexHints = require("../../../src/shared/rules/CodexHints")
local Content = require("../../../src/shared/content/Content")
local EventPay = require("../../../src/shared/rules/EventPay")
local Lookup = require("../../../src/shared/rules/Lookup")
local Progress = require("../../../src/shared/rules/Progress")
local RecipeBook = require("../../../src/shared/rules/RecipeBook")
local Recore = require("../../../src/shared/rules/Recore")
local Sealed = require("../../../src/shared/rules/Sealed")
local Sources = require("../../../src/shared/rules/Sources")
local Strings = require("../../../src/shared/content/Strings")
local Throughput = require("../../../src/shared/rules/Throughput")
local Upgrades = require("../../../src/shared/rules/Upgrades")
local Vault = require("../../../src/shared/rules/Vault")
local VisualFx = require("../../../src/shared/rules/VisualFx")
local Wallet = require("../../../src/shared/rules/Wallet")
local WorldConfig = require("../../../src/shared/WorldConfig")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function pack(...: any): { any }
	return { ... }
end

-- A list of anything, which a table literal of mixed types can't be.
local function list(...: any): { any }
	return { ... }
end

describe("Sealed", function()
	describe("isOff", function()
		it("is never off on the Top Level or a floor that is open", function()
			expect(Sealed.isOff(0, 1, true)).toBe(false)
			expect(Sealed.isOff(1, 1, true)).toBe(false)
			expect(Sealed.isOff(3, 3, true)).toBe(false)
		end)

		it("is off one floor past the deepest open one", function()
			expect(Sealed.isOff(2, 1, true)).toBe(true)
			expect(Sealed.isOff(4, 3, true)).toBe(true)
		end)

		it("counts a player who has opened nothing as having the first floor", function()
			expect(Sealed.isOff(1, 0, true)).toBe(false)
			expect(Sealed.isOff(2, 0, true)).toBe(true)
		end)

		it("is on the last layer, but not past it in the pool", function()
			expect(Sealed.isOff(WorldConfig.LAYER_COUNT, 1, true)).toBe(true)
			expect(Sealed.isOff(WorldConfig.LAYER_COUNT + 1, 1, true)).toBe(false)
		end)

		it("is never off while falling", function()
			expect(Sealed.isOff(4, 1, false)).toBe(false)
		end)
	end)

	describe("ledgeOpen", function()
		it("opens the ledges down to the deepest open layer, and the first for anyone", function()
			expect(Sealed.ledgeOpen(1, 0)).toBe(true)
			expect(Sealed.ledgeOpen(3, 3)).toBe(true)
			expect(Sealed.ledgeOpen(4, 3)).toBe(false)
		end)
	end)

	describe("watch", function()
		it("moves someone on the check that reaches the count, and starts counting again", function()
			expect(pack(Sealed.watch(0, true))).toEqual(list(1, false))
			expect(pack(Sealed.watch(Sealed.CHECKS - 1, true))).toEqual(list(0, true))
		end)

		it("starts again when a check finds them back where they may be", function()
			expect(pack(Sealed.watch(1, false))).toEqual(list(0, false))
			expect(pack(Sealed.watch(0, false))).toEqual(list(0, false))
		end)
	end)
end)

describe("Calm", function()
	local tuning = Content.events.calm

	local function progress(quest: number, deepest: number?, recores: number?): any
		return { deepest = deepest or 1, recores = recores or 0, layers = { { quest = quest } } }
	end

	it("is new up to the quest that ends it, and not after", function()
		expect(Calm.isNew(progress(1))).toBe(true)
		expect(Calm.isNew(progress(tuning.quest))).toBe(true)
		expect(Calm.isNew(progress(tuning.quest + 1))).toBe(false)
	end)

	it("isn't new deeper down or after a Recore", function()
		expect(Calm.isNew(progress(1, 2))).toBe(false)
		expect(Calm.isNew(progress(1, 1, 1))).toBe(false)
	end)

	it("isn't new with no layers at all", function()
		expect(Calm.isNew({ deepest = 1, recores = 0, layers = {} })).toBe(false)
	end)

	it("lets anything start at first", function()
		local state = Calm.new()
		expect(Calm.canStart(state, 0, "meteor")).toBe(true)
		expect(Calm.canStart(state, 0, "vein")).toBe(true)
		expect(Calm.canStart(state, 0, "event")).toBe(true)
	end)

	it("keeps exactly the gap between two surprises", function()
		local state = Calm.new()
		Calm.started(state, 100)
		expect(Calm.canStart(state, 100 + tuning.gapSeconds - 0.01, "meteor")).toBe(false)
		expect(Calm.canStart(state, 100 + tuning.gapSeconds, "meteor")).toBe(true)
	end)

	it("keeps a vein back for a while after an event, but not a meteor", function()
		local state = Calm.new()
		Calm.eventEnded(state, 500)
		expect(Calm.canStart(state, 500 + tuning.veinAfterEventSeconds - 0.01, "vein")).toBe(false)
		expect(Calm.canStart(state, 500 + tuning.veinAfterEventSeconds, "vein")).toBe(true)
		expect(Calm.canStart(state, 500, "meteor")).toBe(true)
	end)
end)

describe("VisualFx", function()
	it("clamps a level below Full or past Minimal", function()
		expect(VisualFx.of(0)).toBe(VisualFx.of(VisualFx.FULL))
		expect(VisualFx.of(-5)).toBe(VisualFx.of(VisualFx.FULL))
		expect(VisualFx.of(4)).toBe(VisualFx.of(VisualFx.MINIMAL))
	end)

	it("makes no particles for none or fewer", function()
		expect(VisualFx.particles(VisualFx.FULL, 0)).toBe(0)
		expect(VisualFx.particles(VisualFx.FULL, -3)).toBe(0)
	end)

	it("keeps at least one particle at a level that keeps any", function()
		expect(VisualFx.particles(VisualFx.MINIMAL, 1)).toBe(1)
		expect(VisualFx.particles(VisualFx.REDUCED, 1)).toBe(1)
		expect(VisualFx.particles(VisualFx.FULL, 1)).toBe(1)
	end)

	it("rounds a share of many to the nearest", function()
		expect(VisualFx.particles(VisualFx.REDUCED, 5)).toBe(3)
		expect(VisualFx.particles(VisualFx.MINIMAL, 12)).toBe(2)
		expect(VisualFx.particles(VisualFx.FULL, 12)).toBe(12)
	end)
end)

describe("Throughput", function()
	it("gives a Drill's items a minute at each Mk", function()
		expect(pack(Throughput.of("drill", 1))).toEqual(list("rate", 30))
		expect(pack(Throughput.of("drill", 3))).toEqual(list("rate", 120))
	end)

	it("gives a machine's quickest plain recipe a minute at each Mk", function()
		expect(pack(Throughput.of("forge", 1))).toEqual(list("rate", 60))
		expect(pack(Throughput.of("forge", 3))).toEqual(list("rate", 240))
	end)

	it("gives a Generator's boost in percent", function()
		expect(pack(Throughput.of("generator", 1))).toEqual(list("boost", 5))
	end)

	it("gives nothing for what a Mk doesn't speed up", function()
		expect(pack(Throughput.of("cash_portal", 1))).toEqual(list(nil, 0))
		expect(pack(Throughput.of("belt", 2))).toEqual(list(nil, 0))
	end)

	it("gives nothing for a Mk past the last, below the first, or a building that isn't in the game", function()
		expect(pack(Throughput.of("drill", 4))).toEqual(list(nil, 0))
		expect(pack(Throughput.of("drill", 0))).toEqual(list(nil, 0))
		expect(pack(Throughput.of("nothing", 1))).toEqual(list(nil, 0))
	end)
end)

describe("Sources", function()
	it("finds an ore on the first floor with a rock for it", function()
		expect(Sources.layerOf("sunstone_ore")).toBe(1)
		expect(Sources.layerOf("stardust")).toBe(6)
	end)

	it("finds what a mixed vein gives besides its ore", function()
		expect(Sources.layerOf("bolt_crystal")).toBe(5)
	end)

	it("puts something made on the deepest layer of what goes into it", function()
		expect(Sources.layerOf("sunstone_bar")).toBe(1)
		expect(Sources.layerOf("glow_lantern")).toBe(3)
		expect(Sources.layerOf("heat_engine")).toBe(4)
		expect(Sources.layerOf("pocket_star")).toBe(6)
	end)

	it("goes by a plain recipe, not a boosted one", function()
		-- A boosted recipe makes Magma Cells from Bolt Crystals too, which are deeper.
		expect(Sources.layerOf("magma_cell")).toBe(4)
	end)

	it("is nil for gems and what isn't in the game, every time it is asked", function()
		expect(Sources.layerOf("gem_rare")).toBe(nil)
		expect(Sources.layerOf("nothing")).toBe(nil)
		expect(Sources.layerOf("nothing")).toBe(nil)
	end)
end)

describe("CodexHints", function()
	it("knows nothing of what isn't in the game", function()
		expect(pack(CodexHints.of("nothing"))).toEqual(list("unknown", {}))
	end)

	it("sends the player to a Drill for an ore and for a Geode", function()
		expect(pack(CodexHints.of("sunstone_ore"))).toEqual(list("mineOre", { layer = 1 }))
		expect(pack(CodexHints.of("geode"))).toEqual(list("drillGeode", { layer = 2 }))
	end)

	it("sends the player to the Cracker for a gem", function()
		expect(pack(CodexHints.of("gem_common"))).toEqual(list("crackGeodes", {}))
		expect(pack(CodexHints.of("gem_secret"))).toEqual(list("crackGeodes", {}))
	end)

	it("names the machine for something made", function()
		expect(pack(CodexHints.of("sunstone_bar"))).toEqual(list("makeIn", { machine = Strings.buildings.forge.name }))
		expect(pack(CodexHints.of("sun_prism"))).toEqual(list("makeIn", { machine = Strings.buildings.assembler.name }))
	end)

	it("has a string for every hint it gives", function()
		for _, item in Content.items do
			local text = CodexHints.text(item.id)
			expect(type(text) == "string" and #text > 0 and not string.find(text, "{", 1, true)).toBe(true)
		end
	end)
end)

describe("Codex", function()
	describe("makerFrom", function()
		it("finds the plain recipe that makes something", function()
			local maker = Codex.makerFrom("sunstone_bar", false) :: Codex.Maker
			expect(maker.by).toEqual({ "forge" })
			expect(maker.inputs).toEqual({ { item = "sunstone_ore", count = 1 } })
		end)

		it("looks only among the boosted ones when asked", function()
			expect(Codex.makerFrom("sunstone_bar", true)).toBe(nil)
			local maker = Codex.makerFrom("volt_coil", true) :: Codex.Maker
			expect(maker.by).toEqual({ "assembler" })
		end)

		it("adds the pickaxe for a gem, which a geode node gives by hand too", function()
			expect((Codex.makerFrom("gem_common", false) :: Codex.Maker).by).toEqual({ "cracker", "pickaxe" })
		end)

		it("finds a gem that only a boosted recipe holds only there", function()
			expect(Codex.makerFrom("gem_secret", false)).toBe(nil)
			expect((Codex.makerFrom("gem_secret", true) :: Codex.Maker).by).toEqual({ "cracker", "pickaxe" })
		end)

		it("is nil for an ore and for what isn't in the game", function()
			expect(Codex.makerFrom("sunstone_ore", false)).toBe(nil)
			expect(Codex.makerFrom("nothing", true)).toBe(nil)
		end)
	end)

	describe("luck", function()
		it("is nothing for no entries, a whole step away", function()
			expect(Codex.luck(0)).toEqual({ percent = 0, into = 0, step = 10, left = 10 })
		end)

		it("is one short of a step at nine", function()
			expect(Codex.luck(9)).toEqual({ percent = 0, into = 9, step = 10, left = 1 })
		end)

		it("takes a step exactly at ten", function()
			expect(Codex.luck(10)).toEqual({ percent = 1, into = 0, step = 10, left = 10 })
		end)

		it("can reach every entry there is", function()
			expect(Codex.luck(Codex.TOTAL).percent).toBe(Codex.TOTAL // 10)
		end)
	end)

	describe("claim", function()
		it("pays nothing for what wasn't found, or for a variant that isn't in the game", function()
			local state = Codex.new()
			expect(Codex.claim(state, { item = "sunstone_ore", variant = Lookup.PLAIN })).toBe(nil)
			state.sunstone_ore = { nothing = false }
			expect(Codex.claim(state, { item = "sunstone_ore", variant = "nothing" })).toBe(nil)
		end)

		it("doesn't find what was sold none of", function()
			local state = Codex.new()
			expect(Codex.find(state, { sunstone_ore = { [Lookup.PLAIN] = 0 } })).toEqual({})
			expect((Codex.count(state))).toBe(0)
		end)
	end)

	describe("unpack", function()
		it("ignores a claimed bit with no found bit", function()
			local state = Codex.unpack({ { item = "sunstone_ore", found = 0b1, claimed = 0b11 } })
			expect(state).toEqual({ sunstone_ore = { [Lookup.PLAIN] = true } })
		end)

		it("leaves out an item with nothing found", function()
			expect(Codex.unpack({ { item = "sunstone_ore", found = 0, claimed = 0 } })).toEqual({})
		end)

		it("ignores bits past the last variant", function()
			local bit = bit32.lshift(1, #Content.variants)
			expect(Codex.unpack({ { item = "sunstone_ore", found = bit, claimed = bit } })).toEqual({})
		end)
	end)
end)

describe("Progress", function()
	describe("goal", function()
		it("is the quest's own goal before a Recore", function()
			local state = Progress.new()
			expect(Progress.goal(state, 1, 2)).toBe(Content.quests[1][2].goal)
		end)

		it("is smaller on a layer cleared before, rounded up, and counts ore carried by hand", function()
			local state = Progress.new()
			state.cleared = 1
			local goal = Progress.goal(state, 1, 2) :: any
			expect(goal.count).toBe(math.ceil(20 * Content.tuning.recore.questPermille / 1000))
			expect(goal.by).toBe(nil)
			expect(Progress.goal(state, 1, 1).count).toBe(2)
		end)

		it("leaves the content alone", function()
			local state = Progress.new()
			state.cleared = 6
			Progress.goal(state, 1, 2)
			expect(Content.quests[1][2].goal.count).toBe(20)
			expect((Content.quests[1][2].goal :: any).by).toBe("belt")
		end)

		it("keeps a goal for buildings as it is", function()
			local state = Progress.new()
			state.cleared = 1
			expect(Progress.goal(state, 1, 5)).toBe(Content.quests[1][5].goal)
		end)

		it("is full size one layer past the last cleared", function()
			local state = Progress.new()
			state.cleared = 1
			expect(Progress.goal(state, 2, 1)).toBe(Content.quests[2][1].goal)
		end)
	end)

	describe("coreCharge", function()
		it("is empty at the start and fills by each quest's share", function()
			local state = Progress.new()
			expect(Progress.coreCharge(state)).toBe(0)
			state.layers[1].sold = 5
			expect(Progress.coreCharge(state)).toBeCloseTo(1 / #Content.quests[1])
		end)

		it("doesn't overfill when more is sold than the goal", function()
			local state = Progress.new()
			state.layers[1].sold = 500
			expect(Progress.coreCharge(state)).toBeCloseTo(1 / #Content.quests[1])
		end)

		it("is full once every quest is done", function()
			local state = Progress.new()
			state.layers[1].quest = #Content.quests[1] + 1
			expect(Progress.coreCharge(state)).toBe(1)
		end)
	end)

	describe("isUnlocked", function()
		it("is false for a building that isn't in the game, or isn't unlocked", function()
			local state = Progress.new()
			expect(Progress.isUnlocked(state, "nothing")).toBe(false)
			expect(Progress.isUnlocked(state, "drill")).toBe(false)
		end)

		it("allows the first tier, and those unlocked, but not one past", function()
			local state = Progress.new()
			state.buildings.drill = true
			expect(Progress.isUnlocked(state, "drill")).toBe(true)
			expect(Progress.isUnlocked(state, "drill", 2)).toBe(false)
			state.tiers.drill = 2
			expect(Progress.isUnlocked(state, "drill", 2)).toBe(true)
			expect(Progress.isUnlocked(state, "drill", 3)).toBe(false)
		end)

		it("goes by the Belt's tier for what shares it", function()
			local state = Progress.new()
			state.buildings.bridge = true
			state.tiers.belt = 3
			expect(Progress.isUnlocked(state, "bridge", 3)).toBe(true)
		end)
	end)

	describe("counts", function()
		it("counts the item a goal asks for, and nothing else", function()
			local goal = Content.quests[1][1].goal
			expect(Progress.counts(goal, "sunstone_ore")).toBe(true)
			expect(Progress.counts(goal, "sunstone_bar")).toBe(false)
		end)

		it("doesn't count ore carried by hand for a goal for what a belt brings", function()
			local goal = Content.quests[1][2].goal
			expect(Progress.counts(goal, "sunstone_ore", true)).toBe(false)
			expect(Progress.counts(goal, "sunstone_ore", false)).toBe(true)
		end)

		it("counts any item with the tag, and nothing for a goal for buildings", function()
			local gems = Content.quests[2][3].goal
			expect(Progress.counts(gems, "gem_secret")).toBe(true)
			expect(Progress.counts(gems, "geode")).toBe(false)
			expect(Progress.counts(gems, "nothing")).toBe(false)
			expect(Progress.counts(Content.quests[1][5].goal, "drill")).toBe(false)
		end)
	end)

	describe("countHave", function()
		it("counts buildings of the type at the tier or higher", function()
			local goal = Content.quests[1][8].goal -- two Forges at Mk 2
			local standing: { Progress.Standing } = {
				{ typeId = "forge", tier = 1 },
				{ typeId = "forge", tier = 2 },
				{ typeId = "forge", tier = 3 },
				{ typeId = "drill", tier = 3 },
			}
			expect(Progress.countHave(goal, standing)).toBe(2)
			expect(Progress.countHave(goal, {})).toBe(0)
		end)

		it("is 0 for a goal for items", function()
			expect(Progress.countHave(Content.quests[1][1].goal, { { typeId = "drill", tier = 1 } })).toBe(0)
		end)
	end)

	describe("claimSparks", function()
		it("pays for a first item and each variant, and nothing for a variant that isn't in the game", function()
			local sparks = Content.tuning.sparks
			expect(Progress.claimSparks(Lookup.PLAIN)).toBe(sparks.firstOfItem)
			expect(Progress.claimSparks("voidheart")).toBe(sparks.firstOfVariant.voidheart)
			expect(Progress.claimSparks("nothing") :: number?).toBe(nil)
		end)
	end)

	describe("rushReward", function()
		it("pays the Sparks even for a factory that earns nothing", function()
			expect(Progress.rushReward(0)).toEqual({ cash = 0, sparks = Content.tuning.sparks.rushQuest })
		end)

		it("pays whole cash for some time's worth of income", function()
			local seconds = Content.tuning.rushQuestIncomeSeconds
			expect(Progress.rushReward(1.5).cash).toBe(math.floor(1.5 * seconds))
			expect(Progress.rushReward(0.001).cash).toBe(0)
		end)
	end)

	describe("readyLayer", function()
		it("is nil until the last quest is claimed", function()
			local state = Progress.new()
			expect(Progress.readyLayer(state)).toBe(nil)
			state.layers[1].quest = #Content.quests[1]
			expect(Progress.readyLayer(state)).toBe(nil)
			state.layers[1].quest = #Content.quests[1] + 1
			expect(Progress.readyLayer(state)).toBe(2)
		end)

		it("is nil after the finale, where there is nowhere deeper", function()
			local state = Progress.new()
			state.deepest = #Content.quests
			state.layers = {}
			for layer = 1, #Content.quests do
				state.layers[layer] = { quest = 99, sold = 0 }
			end
			expect(Progress.readyLayer(state)).toBe(nil)
			expect(Progress.breakThrough(state)).toEqual({})
		end)
	end)
end)

describe("RecipeBook.itemFor", function()
	it("is the item itself for an item", function()
		expect(RecipeBook.itemFor("sunstone_ore")).toBe("sunstone_ore")
		expect(RecipeBook.itemFor("geode")).toBe("geode")
	end)

	it("is the first item with a tag, or of a kind", function()
		expect(RecipeBook.itemFor("gem")).toBe("gem_common")
		expect(RecipeBook.itemFor("ore")).toBe("sunstone_ore")
		expect(RecipeBook.itemFor("fuel")).toBe("magma_cell")
	end)

	it("is nil for anything else", function()
		expect(RecipeBook.itemFor("nothing")).toBe(nil)
		expect(RecipeBook.itemFor("")).toBe(nil)
	end)
end)

describe("Wallet", function()
	local function levels(boost: number): Upgrades.Levels
		local made = Upgrades.new()
		made.core_boost = boost
		return made
	end

	describe("lastingPermille", function()
		it("is 1,000 with no shards and no levels", function()
			expect(Wallet.lastingPermille(0)).toBe(1000)
			expect(Wallet.lastingPermille(0, levels(1))).toBe(1000)
		end)

		it("adds each shard", function()
			expect(Wallet.lastingPermille(1)).toBe(1000 + Content.tuning.shardBonusPermille)
		end)

		it("multiplies shards by Core Boost, rounding down", function()
			expect(Wallet.lastingPermille(0, levels(2))).toBe(1100)
			expect(Wallet.lastingPermille(2, levels(2))).toBe(1100 * 1100 // 1000)
			expect(Wallet.lastingPermille(1, levels(2))).toBe(1050 * 1100 // 1000)
		end)
	end)

	describe("passingPermille", function()
		it("adds friends up to the most, exactly", function()
			local tuning = Content.tuning
			local most = tuning.friendBoostMaxPermille // tuning.friendBoostPermille
			expect(Wallet.passingPermille({ friends = most })).toBe(1000 + tuning.friendBoostMaxPermille)
			expect(Wallet.passingPermille({ friends = most + 1 })).toBe(1000 + tuning.friendBoostMaxPermille)
			expect(Wallet.passingPermille({ friends = 0 })).toBe(1000)
		end)
	end)

	describe("spend", function()
		it("spends exactly what there is, but not one more", function()
			local wallet = Wallet.new()
			wallet.cash = 50
			expect(Wallet.spend(wallet, { currency = "cash", amount = 51 })).toBe(false)
			expect(wallet.cash).toBe(50)
			expect(Wallet.spend(wallet, { currency = "cash", amount = 50 })).toBe(true)
			expect(wallet.cash).toBe(0)
		end)

		it("spends Sparks from Sparks only", function()
			local wallet = Wallet.new()
			wallet.cash, wallet.sparks = 1_000, 3
			expect(Wallet.spend(wallet, { currency = "sparks", amount = 4 })).toBe(false)
			expect(Wallet.spend(wallet, { currency = "sparks", amount = 3 })).toBe(true)
			expect(wallet.cash).toBe(1_000)
			expect(wallet.sparks).toBe(0)
		end)

		it("spends nothing for free", function()
			local wallet = Wallet.new()
			expect(Wallet.spend(wallet, { currency = "cash", amount = 0 })).toBe(true)
			expect(wallet.cash).toBe(Content.tuning.startingCash)
		end)
	end)

	describe("earn", function()
		it("keeps the carry when nothing is sold", function()
			local wallet = Wallet.new()
			wallet.carry = 400
			expect(pack(Wallet.earn(wallet, {}))).toEqual({ 0, 0 })
			expect(wallet.carry).toBe(400)
		end)
	end)

	describe("liveRate", function()
		it("is nothing before a whole second has passed, or for a clock that went back", function()
			local rate = Wallet.newRate(100)
			Wallet.record(rate, 100.5, 50, 0.5)
			expect(Wallet.liveRate(rate, 100.9)).toBe(0)
			expect(Wallet.liveRate(Wallet.newRate(100), 90)).toBe(0)
		end)
	end)

	describe("offlinePay", function()
		it("pays nothing for no time or no rate", function()
			expect(Wallet.offlinePay(10, 0, Upgrades.new())).toBe(0)
			expect(Wallet.offlinePay(0, 3_600, Upgrades.new())).toBe(0)
		end)

		it("pays for exactly the cap, and no more for a second past it", function()
			local _, hours = Upgrades.vault(Upgrades.new())
			local cap = hours * 3600
			expect(Wallet.offlinePay(2, cap + 1, Upgrades.new())).toBe(Wallet.offlinePay(2, cap, Upgrades.new()))
			expect(Wallet.offlinePay(2, cap - 1, Upgrades.new()) < Wallet.offlinePay(2, cap, Upgrades.new())).toBe(true)
		end)
	end)
end)

describe("Vault", function()
	local least = Content.tuning.vault.leastSeconds

	it("stays empty one second short of the least time away, and fills at exactly it", function()
		local vault = Vault.new()
		expect(Vault.fill(vault, 10, least - 1, Upgrades.new())).toBe(0)
		expect(vault).toEqual({ cash = 0, seconds = 0 })
		local paid = Vault.fill(vault, 10, least, Upgrades.new())
		expect(paid).toBe(Wallet.offlinePay(10, least, Upgrades.new()))
		expect(vault).toEqual({ cash = paid, seconds = least })
	end)

	it("doesn't count the time when there is nothing to pay for it", function()
		local vault = Vault.new()
		expect(Vault.fill(vault, 0, 3_600, Upgrades.new())).toBe(0)
		expect(vault.seconds).toBe(0)
	end)

	it("claims nothing from an empty vault", function()
		local vault = Vault.new()
		expect(Vault.claim(vault)).toBe(0)
		expect(Vault.claim(vault)).toBe(0)
	end)
end)

describe("Recore", function()
	local tuning = Content.tuning.recore

	it("pays nothing for no cash", function()
		expect(Recore.shardsFor(0)).toBe(0)
	end)

	it("pays the shards exactly at the cash they are worth, and one fewer a dollar short", function()
		expect(Recore.shardsFor(tuning.cash)).toBe(tuning.shards)
		expect(Recore.shardsFor(tuning.cash - 1)).toBe(tuning.shards - 1)
		-- Eight times the cash is twice the shards, as the cube root of 8 is 2.
		expect(Recore.shardsFor(8 * tuning.cash)).toBe(2 * tuning.shards)
		expect(Recore.shardsFor(8 * tuning.cash - 1)).toBe(2 * tuning.shards - 1)
	end)

	it("never gains less than nothing", function()
		local wallet = Wallet.new()
		wallet.lifetime, wallet.shards = tuning.cash, tuning.shards + 5
		expect(Recore.gain(wallet)).toBe(0)
	end)

	it("refuses one that isn't available, and changes nothing", function()
		local wallet, progress, upgrades = Wallet.new(), Progress.new(), Upgrades.new()
		wallet.cash = 500
		expect(function()
			Recore.apply(wallet, progress, upgrades)
		end).toThrow("isn't available")
		expect(wallet.cash).toBe(500)
		expect(progress.recores).toBe(0)
	end)

	it("has no Star Beacon before the finale", function()
		expect(Recore.beacon(Progress.new())).toBe(nil)
	end)
end)

describe("EventPay", function()
	local function ending(kind: string, changes: { [string]: any }?): EventPay.Ending<string>
		local made: any = {
			kind = kind,
			cracked = false,
			sparks = 5,
			present = { a = true, b = true },
			takers = { a = true },
			prized = {},
		}
		for key, value in (changes or {}) :: { [string]: any } do
			made[key] = value
		end
		return made
	end

	describe("atEnd", function()
		it("pays nobody when there are no Sparks", function()
			expect(EventPay.atEnd(ending("goldRush", { sparks = 0 }))).toEqual({})
		end)

		it("pays everyone there for Gold Rush and Overdrive", function()
			for _, kind in { "goldRush", "overdrive" } do
				local paid = EventPay.atEnd(ending(kind))
				expect(paid).toEqual({ a = { sparks = 5, escaped = false }, b = { sparks = 5, escaped = false } })
			end
		end)

		it("pays only those who took part in the others, and who are still there", function()
			local paid = EventPay.atEnd(ending("meteorShower", { takers = { a = true, gone = true } }))
			expect(paid).toEqual({ a = { sparks = 5, escaped = false } })
		end)

		it("says the Giant Geode escaped when it didn't crack, and not when it did", function()
			expect(EventPay.atEnd(ending("giantGeode")).a.escaped).toBe(true)
			expect(EventPay.atEnd(ending("giantGeode", { cracked = true })).a.escaped).toBe(false)
		end)

		it("pays nothing more to whoever got the prize", function()
			expect(EventPay.atEnd(ending("giantGeode", { cracked = true, prized = { a = true } }))).toEqual({})
		end)
	end)

	describe("share", function()
		local PLAIN = Lookup.PLAIN

		it("is nothing without cash, or with nothing from the event", function()
			expect(EventPay.share(0, { sunstone_ore = { [PLAIN] = 1 } }, { sunstone_ore = { [PLAIN] = 1 } })).toBe(0)
			expect(EventPay.share(100, {}, { sunstone_ore = { [PLAIN] = 1 } })).toBe(0)
		end)

		it("is everything when all of it was from the event", function()
			local sold = { sunstone_ore = { [PLAIN] = 3 } }
			expect(EventPay.share(77, sold, sold)).toBe(77)
		end)

		it("is never more than the cash, even when told more came from the event than was sold", function()
			local fromEvent = { sunstone_ore = { [PLAIN] = 10 } }
			expect(EventPay.share(50, fromEvent, { sunstone_ore = { [PLAIN] = 2 } })).toBe(50)
		end)

		it("is nothing when nothing of value was sold", function()
			expect(EventPay.share(50, { sunstone_ore = { [PLAIN] = 1 } }, {})).toBe(0)
		end)

		it("rounds down to whole dollars", function()
			-- One ore of three is a third of 100.
			expect(EventPay.share(100, { sunstone_ore = { [PLAIN] = 1 } }, { sunstone_ore = { [PLAIN] = 3 } })).toBe(33)
		end)
	end)
end)
