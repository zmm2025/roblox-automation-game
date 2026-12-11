--!strict

local Content = require("../../../src/shared/content/Content")
local Luck = require("../../../src/shared/rules/Luck")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- Counts the variants that come due.
local function count(clock: Luck.Clock, seconds: number, permille: number): { [string]: number }
	local total: { [string]: number } = {}
	for _ = 1, seconds do
		for _, variant in Luck.step(clock, 1, permille, true) do
			total[variant] = (total[variant] or 0) + 1
		end
	end
	return total
end

describe("draw", function()
	it("averages the mean", function()
		local total = 0
		for draw = 1, 20_000 do
			local wait = Luck.draw(9, 2, draw, 90)
			expect(wait > 0).toBe(true)
			total += wait
		end
		expect(total / 20_000).toBeCloseTo(90, 2)
	end)

	it("is exponential: about 63% are under the mean", function()
		local under = 0
		for draw = 1, 20_000 do
			if Luck.draw(4, 3, draw, 600) < 600 then
				under += 1
			end
		end
		expect(under / 20_000).toBeCloseTo(0.632, 0.01)
	end)

	it("depends on the seed, the variant and the draw, and nothing else", function()
		expect(Luck.draw(1, 2, 3, 90)).toBe(Luck.draw(1, 2, 3, 90))
		expect(Luck.draw(1, 2, 3, 90)).never.toBe(Luck.draw(2, 2, 3, 90))
		expect(Luck.draw(1, 2, 3, 90)).never.toBe(Luck.draw(1, 3, 3, 90))
		expect(Luck.draw(1, 2, 3, 90)).never.toBe(Luck.draw(1, 2, 4, 90))
	end)
end)

describe("step", function()
	it("has a countdown for every variant but the plain one", function()
		local clock = Luck.new(1)
		expect(#clock.countdowns).toBe(#Content.variants - 1)
		expect(clock.countdowns[1].variant).toBe("shiny")
	end)

	it("brings variants as often as the content says", function()
		local total = count(Luck.new(2), 200_000, 1_000)
		expect(total.shiny / (200_000 / 90)).toBeCloseTo(1, 0.08)
		expect(total.golden / (200_000 / 600)).toBeCloseTo(1, 0.2)
	end)

	it("brings them five times as often with five times the luck", function()
		local total = count(Luck.new(2), 100_000, 5_000)
		expect(total.shiny / (500_000 / 90)).toBeCloseTo(1, 0.08)
	end)

	it("gives the same waits however the time is cut up", function()
		local whole, parts = Luck.new(6), Luck.new(6)
		local wait = whole.countdowns[1].left
		expect(#Luck.step(whole, wait / 2 + 0.01, 2_000, true)).toBe(1)
		Luck.step(parts, wait / 4, 1_000, true)
		expect(Luck.step(parts, wait / 4, 1_000, true)).toEqual({})
		expect(Luck.step(parts, wait / 4 + 0.01, 2_000, true)).toEqual({ "shiny" })
		expect(parts.countdowns[1].left).toBe(whole.countdowns[1].left)
	end)

	it("holds one that is due until a drill is active", function()
		local clock = Luck.new(6)
		for _ = 1, 10 do
			expect(Luck.step(clock, 10_000, 1_000, false)).toEqual({})
		end
		local due = Luck.step(clock, 0.1, 1_000, true)
		expect(table.find(due, "shiny")).toBe(1)
		-- Only one was held, however long it waited.
		expect(table.find(Luck.step(clock, 0.1, 1_000, true), "shiny")).toBe(nil)
		expect(clock.countdowns[1].draws).toBe(2)
	end)
end)

describe("permille", function()
	it("is 1,000 with nothing", function()
		expect(Luck.permille({})).toBe(1_000)
	end)

	it("gains 1% for every ten Codex entries", function()
		expect(Luck.permille({ codexEntries = 9 })).toBe(1_000)
		expect(Luck.permille({ codexEntries = 10 })).toBe(1_010)
		expect(Luck.permille({ codexEntries = 39 })).toBe(1_030)
	end)

	it("adds friends, up to a limit, and multiplies by an event", function()
		expect(Luck.permille({ friends = 2 })).toBe(1_200)
		expect(Luck.permille({ friends = 5 })).toBe(1_300)
		expect(Luck.permille({ codexEntries = 20, friends = 1, eventPermille = 5_000 })).toBe(5_600)
	end)
end)

describe("pick", function()
	it("picks each drill about as often, and the same ones for the same seed", function()
		local first, second = Luck.new(8), Luck.new(8)
		local picks = { 0, 0, 0, 0 }
		for _ = 1, 4_000 do
			local pick = Luck.pick(first, 4)
			expect(Luck.pick(second, 4)).toBe(pick)
			picks[pick] += 1
		end
		for _, times in picks do
			expect(times).toBeCloseTo(1_000, 100)
		end
	end)
end)
