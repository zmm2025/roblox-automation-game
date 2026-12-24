--!strict

local Content = require("../../../src/shared/content/Content")
local Recore = require("../../../src/shared/rules/Recore")
local Upgrades = require("../../../src/shared/rules/Upgrades")
local Wallet = require("../../../src/shared/rules/Wallet")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- Records `amount` a second for a while, ten times a second.
local function run(rate: Wallet.Rate, from: number, seconds: number, amount: number, boosted: boolean?): number
	for tick = 1, seconds * 10 do
		Wallet.record(rate, from + (tick - 1) / 10, amount / 10, 0.1, boosted)
	end
	return from + seconds
end

describe("value", function()
	it("multiplies by the variant", function()
		local full, plain = Wallet.value({
			sunstone_ore = { none = 3, shiny = 1 },
			glowglass = { golden = 2 },
		})
		expect(full).toBe(3 * 2 + 2 * 10 + 11 * 50 * 2)
		expect(plain).toBe(4 * 2 + 2 * 11)
	end)

	it("is nothing for nothing", function()
		local full, plain = Wallet.value({})
		expect(full).toBe(0)
		expect(plain).toBe(0)
	end)
end)

describe("earn", function()
	it("pays for sales", function()
		local wallet = Wallet.new()
		expect(wallet.cash).toBe(Content.tuning.startingCash)
		local paid, steady = Wallet.earn(wallet, { sunstone_ore = { none = 5 } })
		expect(paid).toBe(10)
		expect(steady).toBe(10)
		expect(wallet.cash).toBe(10)
		expect(wallet.lifetime).toBe(10)
	end)

	it("multiplies shards, friends and events together", function()
		local wallet = Wallet.new()
		wallet.shards = 10
		local sold = { sunstone_bar = { none = 100, shiny = 10 } }
		local paid, steady = Wallet.earn(wallet, sold, { friends = 2, eventPermille = 2_000 })
		expect(paid).toBe(1_600 * 1.5 * 1.2 * 2)
		-- Only the shards count towards the rate.
		expect(steady).toBe(880 * 1.5)
	end)

	it("multiplies Core Boost with everything else, and counts it in the rate", function()
		local wallet = Wallet.new()
		wallet.shards = 10
		local levels = Upgrades.new()
		levels.core_boost = 4
		local sold = { sunstone_bar = { none = 100, shiny = 10 } }
		local paid, steady = Wallet.earn(wallet, sold, { friends = 2, eventPermille = 2_000, levels = levels })
		expect(paid).toBe(1_600 * 1.5 * 1.3 * 1.2 * 2)
		expect(steady).toBe(880 * 1.5 * 1.3)
	end)

	it("pays whole cash at every level of Core Boost", function()
		local levels = Upgrades.new()
		local wallet = Wallet.new()
		local thousandths = 0
		for bought = 1, 15 do
			levels.core_boost = bought + 1
			Wallet.earn(wallet, { sunstone_ore = { none = 1 } }, { levels = levels })
			thousandths += 2 * (1_000 + 100 * bought)
			expect(wallet.cash % 1).toBe(0)
			expect(wallet.cash * 1000 + wallet.carry).toBe(thousandths)
		end
	end)

	it("stops adding friends at the most there is", function()
		expect(Wallet.passingPermille({ friends = 3 })).toBe(1_300)
		expect(Wallet.passingPermille({ friends = 5 })).toBe(1_300)
		expect(Wallet.passingPermille({})).toBe(1_000)
	end)

	it("loses nothing to rounding over a million small sales", function()
		local wallet = Wallet.new()
		wallet.shards = 1
		local sale = { sunstone_ore = { none = 1 } }
		local paid = 0
		for _ = 1, 1_000_000 do
			paid += (Wallet.earn(wallet, sale, { friends = 1 }))
		end
		-- 2 x 1.05 x 1.1 each.
		expect(wallet.cash).toBe(2_310_000)
		expect(wallet.carry).toBe(0)
		expect(paid).toBe(2_310_000)
	end)

	it("always pays whole cash, and carries the rest", function()
		local wallet = Wallet.new()
		wallet.shards = 1
		for sale = 1, 50 do
			Wallet.earn(wallet, { sunstone_ore = { none = 1 } })
			expect(wallet.cash % 1).toBe(0)
			expect(wallet.cash * 1000 + wallet.carry).toBe(sale * 2_100)
		end
	end)
end)

describe("spend", function()
	it("takes the price, if there is enough", function()
		local wallet = Wallet.new()
		wallet.cash, wallet.sparks = 60, 50
		expect(Wallet.spend(wallet, { currency = "cash", amount = 61 })).toBe(false)
		expect(Wallet.spend(wallet, { currency = "cash", amount = 60 })).toBe(true)
		expect(Wallet.spend(wallet, { currency = "sparks", amount = 51 })).toBe(false)
		expect(Wallet.spend(wallet, { currency = "sparks", amount = 50 })).toBe(true)
		expect(wallet.cash).toBe(0)
		expect(wallet.sparks).toBe(0)
	end)

	it("doesn't count cash given back as earned", function()
		local wallet = Wallet.new()
		Wallet.add(wallet, 100)
		Wallet.spend(wallet, { currency = "cash", amount = 60 })
		Wallet.giveBack(wallet, 60)
		expect(wallet.cash).toBe(100)
		expect(wallet.lifetime).toBe(100)
	end)
end)

describe("liveRate", function()
	it("is the mean of the last ten seconds", function()
		local rate = Wallet.newRate(0)
		local now = run(rate, 0, 30, 5)
		expect(Wallet.liveRate(rate, now)).toBeCloseTo(5)
		now = run(rate, now, 5, 15)
		expect(Wallet.liveRate(rate, now)).toBeCloseTo(10)
		now = run(rate, now, 5, 15)
		expect(Wallet.liveRate(rate, now)).toBeCloseTo(15)
	end)

	it("is the mean so far at first, leaving out the second under way", function()
		local rate = Wallet.newRate(100)
		expect(Wallet.liveRate(rate, 100)).toBe(0)
		Wallet.record(rate, 100.5, 8, 0.1)
		expect(Wallet.liveRate(rate, 100.9)).toBe(0)
		expect(Wallet.liveRate(rate, 102)).toBeCloseTo(4)
	end)

	it("falls to nothing when sales stop, however long the gap", function()
		for _, gap in { 11, 61, 600, 601, 100_000 } do
			local rate = Wallet.newRate(0)
			local now = run(rate, 0, 700, 5)
			expect(Wallet.liveRate(rate, now + gap)).toBe(0)
		end
	end)
end)

describe("offlineRate", function()
	it("is the two minute mean when that is more", function()
		local rate = Wallet.newRate(0)
		local now = run(rate, 0, 480, 10)
		now = run(rate, now, 120, 12)
		expect(Wallet.offlineRate(rate, now)).toBeCloseTo(12, 0.1)
	end)

	it("counts the whole of the last two and ten minutes, and nothing before them", function()
		local rate = Wallet.newRate(0)
		-- Ten seconds just before each stretch and ten at its start, at a pace of their own.
		local now = run(rate, 0, 10, 5000)
		now = run(rate, now, 10, 200)
		now = run(rate, now, 460, 50)
		now = run(rate, now, 10, 800)
		now = run(rate, now, 10, 200)
		-- The last moment before the next ten seconds.
		now = run(rate, now, 110, 100) - 0.1
		expect(Wallet.offlineRate(rate, now)).toBeCloseTo((10 * 200 + 110 * 100) / 120, 0.5)
		expect((Wallet.offlineMean(rate, now))).toBeCloseTo((460 * 50 + 2000 + 8000 + 2000 + 11000) / 600, 0.5)
	end)

	it("carries over all but the newest ten seconds of a visit's ten minutes", function()
		local mean, seconds = Wallet.offlineMean(Wallet.newRate(1000, 100), 1000)
		expect(mean).toBeCloseTo(100, 1e-6)
		expect(seconds).toBe(590)
	end)

	it("gives less for holding items back and selling them all before leaving", function()
		local steady, held = Wallet.newRate(0), Wallet.newRate(0)
		run(steady, 0, 600, 100)
		local now = run(held, run(held, 0, 480, 0), 120, 500)
		expect(Wallet.offlineRate(steady, now)).toBeCloseTo(100, 0.1)
		-- They sold at five times the rate for the last two minutes.
		expect(Wallet.offlineRate(held, now)).toBeCloseTo(300, 6)
	end)

	it("counts a factory that was just made better, for more than its ten minutes", function()
		local rate = Wallet.newRate(0)
		-- The ten minute mean is 180. A factory that now earns five times as much is paid for all of it.
		local now = run(rate, run(rate, 0, 480, 100), 120, 500)
		expect(Wallet.offlineRate(rate, now)).toBeCloseTo(500, 0.1)
		-- One that now earns ten times as much gets three times its ten minute mean of 280, until it has run for longer.
		rate = Wallet.newRate(0)
		now = run(rate, run(rate, 0, 480, 100), 120, 1000)
		expect(Wallet.offlineRate(rate, now)).toBeCloseTo(840, 20)
		now = run(rate, now, 60, 1000)
		expect(Wallet.offlineRate(rate, now)).toBeCloseTo(1000, 0.1)
	end)

	it("is the ten minute mean when that is more", function()
		local rate = Wallet.newRate(0)
		local now = run(rate, 0, 480, 10)
		now = run(rate, now, 120, 0)
		expect(Wallet.offlineRate(rate, now)).toBeCloseTo(8, 0.1)
	end)

	it("counts the last visit for as long as it was measured, and no more", function()
		-- A first visit of two minutes at 10, then two minutes at 60.
		local first = Wallet.newRate(0)
		local mean, seconds = Wallet.offlineMean(first, run(first, 0, 120, 10))
		expect(mean).toBeCloseTo(10, 0.1)
		expect(seconds).toBeCloseTo(120, 0.1)
		local second = Wallet.newRate(1000, mean, seconds)
		mean, seconds = Wallet.offlineMean(second, run(second, 1000, 120, 60))
		expect(mean).toBeCloseTo(35, 0.1)
		expect(seconds).toBeCloseTo(240, 0.1)
		-- Ten minutes at the most.
		local later = Wallet.newRate(2000, mean, 5000)
		mean, seconds = Wallet.offlineMean(later, run(later, 2000, 60, 60))
		expect(seconds <= 600).toBe(true)
	end)

	it("forgets what is more than ten minutes old", function()
		local rate = Wallet.newRate(0)
		local now = run(rate, 0, 600, 100)
		now = run(rate, now, 610, 3)
		expect(Wallet.offlineRate(rate, now)).toBeCloseTo(3, 0.01)
		expect(Wallet.offlineRate(rate, now + 5_000)).toBe(0)
	end)

	it("leaves out time when a floor was overcharged", function()
		local rate = Wallet.newRate(0)
		local now = run(rate, 0, 120, 10)
		now = run(rate, now, 40, 30, true)
		expect(Wallet.offlineRate(rate, now)).toBeCloseTo(10)
		expect(Wallet.liveRate(rate, now)).toBeCloseTo(30)
	end)

	it("doesn't take one early sale for a fortune", function()
		local rate = Wallet.newRate(0)
		Wallet.record(rate, 0, 1_000, 0.1)
		expect(Wallet.offlineRate(rate, 0.1)).toBeCloseTo(100)
	end)

	it("is the share of the factory that is left, and all of it once that is back", function()
		local rate = Wallet.newRate(0, 8)
		Wallet.standing(rate, 0, 400)
		local now = run(rate, 0, 120, 10)
		local before, live = Wallet.offlineRate(rate, now), Wallet.liveRate(rate, now)
		Wallet.standing(rate, now, 300)
		expect(Wallet.offlineRate(rate, now)).toBeCloseTo(before * 3 / 4, 0.1)
		expect(Wallet.liveRate(rate, now)).toBe(live)
		Wallet.standing(rate, now, 0)
		expect(Wallet.offlineRate(rate, now)).toBe(0)
		Wallet.standing(rate, now, 400)
		expect(Wallet.offlineRate(rate, now)).toBe(before)
		-- Never more than was earned.
		Wallet.standing(rate, now, 4_000)
		expect(Wallet.offlineRate(rate, now)).toBe(before)
	end)

	it("counts the last visit's rate as earned by what stood on joining", function()
		local rate = Wallet.newRate(0, 100)
		Wallet.standing(rate, 0, 1_000)
		expect(Wallet.offlineRate(rate, 0)).toBe(100)
		Wallet.standing(rate, 0, 250)
		expect(Wallet.offlineRate(rate, 0)).toBe(25)
	end)

	it("keeps a small rate, in the share that is left", function()
		local rate = Wallet.newRate(0, 0.09)
		Wallet.standing(rate, 0, 1_000)
		Wallet.standing(rate, 0, 990)
		expect(Wallet.offlineRate(rate, 0)).toBeCloseTo(0.0891, 1e-6)
	end)

	it("drops the last visit's rate if nothing stood to earn it", function()
		local rate = Wallet.newRate(0, 100)
		Wallet.standing(rate, 0, 0)
		expect(Wallet.offlineRate(rate, 0)).toBe(0)
		Wallet.standing(rate, 0, 1_000)
		expect(Wallet.offlineRate(rate, 0)).toBe(0)
		-- With none of that time to weigh what is earned from here on down.
		expect(Wallet.offlineRate(rate, run(rate, 0, 60, 10))).toBeCloseTo(10, 0.1)
	end)

	it("counts only goods made since the last sale, while the live rate counts them all", function()
		local ONE, NONE = { sunstone_ore = { none = 1 } }, {}
		local rate = Wallet.newRate(0)
		Wallet.standing(rate, 0, 1_000)
		-- Before any sale, whatever was on the belts.
		expect(Wallet.madeSince(rate, NONE, ONE)).toBe(1)
		Wallet.standing(rate, 0, 2_000)
		expect(Wallet.madeSince(rate, NONE, ONE)).toBe(1)
		Wallet.standing(rate, 0, 1_500)
		expect(Wallet.madeSince(rate, NONE, ONE)).toBe(0)
		expect(Wallet.madeSince(rate, ONE, { sunstone_ore = { none = 2 } })).toBe(0.5)
		-- Saved up until it is sold, and used up once.
		expect(Wallet.madeSince(rate, ONE, NONE)).toBe(1)
		expect(Wallet.madeSince(rate, NONE, ONE)).toBe(1)
		expect(Wallet.madeSince(rate, NONE, ONE)).toBe(0)

		for second = 1, 20 do
			Wallet.record(rate, second, 10, 1, false, 0.5)
		end
		expect(Wallet.liveRate(rate, 21)).toBe(10)
		expect(Wallet.offlineRate(rate, 21)).toBeCloseTo(5 * 1_500 / 2_000, 1.3)
	end)

	it("loses only the seconds in which something dear stood for a moment", function()
		local rate = Wallet.newRate(0)
		Wallet.standing(rate, 0, 1_000)
		local now = run(rate, 0, 600, 100)
		Wallet.standing(rate, now, 10_000)
		now = run(rate, now, 5, 100)
		Wallet.standing(rate, now, 1_000)
		expect(Wallet.offlineRate(rate, now)).toBeCloseTo(100, 1.5)
	end)

	it("forgets what stood along with what it earned", function()
		local rate = Wallet.newRate(0)
		Wallet.standing(rate, 0, 1_000)
		local now = run(rate, 0, 600, 100)
		-- Replaced by a cheaper factory that earns as much.
		Wallet.standing(rate, now, 100)
		expect(Wallet.offlineRate(rate, now)).toBeCloseTo(10, 0.5)
		now = run(rate, now, 610, 100)
		expect(Wallet.offlineRate(rate, now)).toBeCloseTo(100, 0.1)
	end)

	it("is nothing for a plot that sold nothing", function()
		expect(Wallet.offlineRate(Wallet.newRate(5), 5)).toBe(0)
	end)
end)

-- About the most that a year of the best factory, never stopping, comes to: past 2^53, where whole numbers have gaps.
describe("a fortune", function()
	local LIFETIME = 1.9e17
	local best = Upgrades.new()
	best.core_boost = #Content.upgrades.core_boost

	local function rich(): Wallet.State
		local wallet = Wallet.new()
		wallet.cash, wallet.lifetime = LIFETIME, LIFETIME
		wallet.shards = Recore.shardsFor(LIFETIME)
		return wallet
	end

	it("still grows with the smallest sale there is", function()
		local wallet = rich()
		local paid = Wallet.earn(wallet, { sunstone_ore = { none = 1 } })
		-- A double holds every 32nd whole number at this size.
		expect(paid > 1000).toBe(true)
		expect(math.abs(wallet.cash - LIFETIME - paid) <= 16).toBe(true)
		expect(wallet.lifetime).toBe(wallet.cash)
	end)

	it("is paid in whole cash, with what is left over under a dollar", function()
		local wallet = rich()
		for count = 1, 200 do
			local paid = Wallet.earn(
				wallet,
				{ pocket_star = { voidheart = count, none = 1 } },
				{ levels = best, friends = 5 }
			)
			expect(paid > 0 and paid % 1 == 0).toBe(true)
			expect(wallet.carry >= 0 and wallet.carry < 1000).toBe(true)
		end
	end)
end)

describe("offlinePay", function()
	local levels = Upgrades.new()

	it("pays half the rate for the time away", function()
		expect(Wallet.offlinePay(10, 3_600, levels)).toBe(18_000)
	end)

	it("stops at the cap", function()
		expect(Wallet.offlinePay(10, 8 * 3_600, levels)).toBe(144_000)
		expect(Wallet.offlinePay(10, 8 * 3_600 + 1, levels)).toBe(144_000)
		expect(Wallet.offlinePay(10, 1e9, levels)).toBe(144_000)
	end)

	it("pays more with a better vault", function()
		expect(Wallet.offlinePay(10, 1e9, { offline_vault = 2 })).toBe(10 * 10 * 3_600 * 0.6)
		expect(Wallet.offlinePay(10, 1e9, { offline_vault = 3 })).toBe(10 * 12 * 3_600 * 0.75)
	end)

	it("pays whole cash, and nothing for a clock that went back", function()
		expect(Wallet.offlinePay(0.333, 100, levels)).toBe(16)
		expect(Wallet.offlinePay(10, -50, levels)).toBe(0)
	end)
end)
