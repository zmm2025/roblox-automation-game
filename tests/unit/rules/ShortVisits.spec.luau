--!strict
-- What the offline rate comes to for honest players who come for a few minutes at a time, against what the better of the
-- last two and the last ten minutes would be, with no limit and carried over whole.

local Content = require("../../../src/shared/content/Content")
local Wallet = require("../../../src/shared/rules/Wallet")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- A visit's income, second by second. `false` is a second that doesn't count, as in an overcharge.
type Visit = { number | false }

-- The least share of the rate without a limit that anyone honest should get, from their second visit on.
local FAIR = 0.85

-- What the simulated players of tools/balance earned in their first 15 minutes, with seed 1: the mean of every ten
-- seconds, in cash a second.
-- stylua: ignore
local INCOMES: { [string]: { number | false } } = {
	casual = {
		0, 0, 0, 0, 0, 1.2, 1.0, 1.0, 1.6, 2.0, 2.0, 2.0, 2.4, 8.6, 7.0, 7.0, 7.0, 7.0, 9.4, 11, 11, 11, 16, 14, 14,
		14, 16, 18, 18, 18, 18, 18, 18, 18, 18, 17, 24, 25, 27, 31, 34, 34, 34, 35, 39, 39, 39, 40, 55, 62, 68, 63,
		73, 73, 73, 73, false, false, false, false, false, false, 99, 102, 99, 90, 95, 104, 106, 106, 106, 106, 108,
		109, 109, 109, 110, 130, 130, 130, 134, 133, 133, 133, 133, 133, 138, 148, 143, 143,
	},
	active = {
		0, 0, 0, 0.6, 1.0, 1.0, 1.8, 2.0, 2.0, 6.0, 7.0, 7.8, 11, 15, 14, 14, 14, 14, 16, 24, 24, 24, 24, 24, 25,
		28, 36, 36, 36, false, false, false, false, false, false, 67, 55, 47, 42, 42, 42, 55, 66, 73, 71, 78, 80,
		91, 101, 106, 106, 112, 112, 114, 118, false, false, false, false, false, false, 147, 147, 147, 135, 132,
		132, 145, 158, 159, 168, 170, 170, 185, 183, 195, 192, 197, 205, 207, 217, 219, 228, 230, 230, 231, 249,
		248, 239, 273,
	},
	idle = {
		0, 0, 0, 0.6, 1.0, 1.0, 1.4, 2.0, 2.0, 2.2, 8.6, 7.0, 10, 15, 14, 14, 14, 14, 15, 22, 24, 24, 24, 24, 25,
		32, 42, 45, 47, 48, 48, 49, 50, 50, 50, 53, 53, 58, 82, 90, 85, 99, 101, 106, 114, 112, 114, 118, 118, 118,
		118, 118, 118, 123, 123, 123, 123, 123, 123, 123, 123, 123, 123, 126, 126, 126, 146, 151, 152, 165, 163,
		163, 182, 181, 184, 184, 191, 196, 201, 208, 211, 220, 220, 220, 222, 241, 237, 236, 271, 300,
	},
}

local function play(visits: { Visit }, isLimited: boolean): { number }
	local vault = Content.tuning.vault
	local limit = vault.mostOfLongPermille
	local rates = {}
	local now = 1000
	local rate, mean, seconds = 0, 0, 0
	for _, visit in visits do
		local measured = if isLimited
			then Wallet.newRate(now, Wallet.carried(rate, mean, seconds))
			else Wallet.newRate(now, rate)
		for _, income in visit do
			now += 1
			Wallet.record(measured, now, if income then income else 0, 1, income == false)
		end
		vault.mostOfLongPermille = if isLimited then limit else math.huge
		rate = Wallet.offlineRate(measured, now)
		vault.mostOfLongPermille = limit
		mean, seconds = Wallet.offlineMean(measured, now)
		table.insert(rates, rate)
		now += 3600
	end
	return rates
end

local function expectFair(visits: { Visit })
	local unlimited, limited = play(visits, false), play(visits, true)
	for i = 2, #visits do
		expect(unlimited[i] > 0).toBe(true)
		expect(limited[i] / unlimited[i] >= FAIR).toBe(true)
	end
end

-- Visits with an income of `at(visit, second)`.
local function visitsOf(count: number, length: number, at: (visit: number, second: number) -> number): { Visit }
	local visits: { Visit } = {}
	for i = 1, count do
		local visit: Visit = {}
		for second = 1, length do
			table.insert(visit, at(i, second))
		end
		table.insert(visits, visit)
	end
	return visits
end

describe("the offline rate in short visits", function()
	for _, minutes in { 2, 3, 5 } do
		local length = minutes * 60

		for name, income in INCOMES do
			it(`is fair to a new player, {name}, who comes for {minutes} minutes at a time`, function()
				local visits: { Visit } = {}
				for from = 0, #income * 10 - length, length do
					local visit: Visit = {}
					for second = from, from + length - 1 do
						table.insert(visit, income[second // 10 + 1])
					end
					table.insert(visits, visit)
				end
				expectFair(visits)
			end)
		end

		it(`is fair to someone who grows by half in every visit of {minutes} minutes`, function()
			-- All through it, as it starts, and as it ends.
			expectFair(visitsOf(12, length, function(visit, second)
				return 100 * 1.5 ^ (visit + second / length)
			end))
			expectFair(visitsOf(12, length, function(visit)
				return 100 * 1.5 ^ visit
			end))
			expectFair(visitsOf(12, length, function(visit, second)
				return 100 * 1.5 ^ (if second > length - 30 then visit + 1 else visit)
			end))
		end)

		it(`is fair to someone who upgrades just before leaving after {minutes} minutes`, function()
			for _, times in { 2, 3, 5 } do
				for _, before in { 30, 60, 120 } do
					expectFair(visitsOf(7, length, function(visit, second)
						local isBetter = visit > 4 or (visit == 4 and second > length - before)
						return if isBetter then 100 * times else 100
					end))
				end
			end
		end)
	end
end)
