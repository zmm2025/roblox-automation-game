--!strict

local Content = require("../../../src/shared/content/Content")
local Lookup = require("../../../src/shared/rules/Lookup")
local Rush = require("../../../src/shared/rules/Rush")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local RUSH = Content.events.rush
local PLAIN = Lookup.PLAIN

local function sold(item: string, count: number): any
	return { [item] = { [PLAIN] = count } }
end

-- Steps until one is offered, a second at a time.
local function offer(state: Rush.State, rates: { [string]: number }, income: number): (Rush.Offer, number)
	for now = 0, 2000 do
		local change = Rush.step(state, now, true, rates, income)
		if change and change.kind == "Offered" then
			return change.offer, now
		end
	end
	error("none was offered")
end

describe("Rush Quests", function()
	it("are never offered in a player's first minutes, then about every five", function()
		for seed = 1, 30 do
			local state = Rush.new(seed, 0)
			expect(state.nextAt >= RUSH.firstSeconds).toBe(true)
			expect(state.nextAt >= RUSH.minIntervalSeconds and state.nextAt <= RUSH.maxIntervalSeconds).toBe(true)
		end
	end)

	it("ask for the item that earns the factory most, about what it would sell in the time", function()
		local state = Rush.new(1, 0)
		local rates = { sunstone_ore = 4, sunstone_bar = 1.5 }
		local made = offer(state, rates, 20)
		expect(made.item).toBe("sunstone_bar")
		-- 1.5 a second for 180 s is 270, and 95% of that is 256.5, which rounds up to 260.
		expect(made.count).toBe(260)
		expect(made.cash).toBe(20 * Content.tuning.rushQuestIncomeSeconds)
		expect(made.sparks).toBe(Content.tuning.sparks.rushQuest)
		expect(made.sold).toBe(0)
	end)

	it("ask for at least a few, in tidy numbers", function()
		expect(Rush.countFor(0.001)).toBe(RUSH.leastCount)
		expect(Rush.countFor(0.1)).toBe(18)
		expect(Rush.countFor(0.2) % 5).toBe(0)
		expect(Rush.countFor(1) % 5).toBe(0)
		expect(Rush.countFor(3) % 10).toBe(0)
	end)

	it("wait while the guide is busy or nothing is sold, and try again later", function()
		local state = Rush.new(1, 0)
		local due = state.nextAt
		expect(Rush.step(state, due, false, { sunstone_bar = 1 }, 10)).toBe(nil)
		expect(state.nextAt).toBe(due + RUSH.retrySeconds)
		expect(Rush.step(state, state.nextAt, true, {}, 10)).toBe(nil)
		expect(state.active).toBe(nil)
	end)

	it("wait until a boosted factory has run as usual for as long as its pace is measured over", function()
		local boostedUntil = 500
		expect(Rush.settled(400, boostedUntil)).toBe(false)
		expect(Rush.settled(boostedUntil + RUSH.measureSeconds - 1, boostedUntil)).toBe(false)
		expect(Rush.settled(boostedUntil + RUSH.measureSeconds, boostedUntil)).toBe(true)
		expect(Rush.settled(RUSH.measureSeconds, 0)).toBe(true)
	end)

	it("are won by selling enough of the item, by belt or by hand, in any variant", function()
		local state = Rush.new(1, 0)
		local made, at = offer(state, { glowglass = 0.1 }, 50)
		expect(Rush.count(state, sold("sporeglass_ore", 100))).toBe(nil)
		local change = assert(Rush.count(state, { glowglass = { [PLAIN] = 10, shiny = 1 } }))
		expect(change.kind).toBe("Progress")
		expect(change.offer.sold).toBe(11)
		local won = assert(Rush.count(state, sold("glowglass", made.count)))
		expect(won.kind).toBe("Won")
		expect(won.offer.sold).toBe(made.count)
		expect(state.active).toBe(nil)
		-- The next one comes some minutes after this one would have ended.
		expect(state.nextAt >= at + RUSH.durationSeconds + RUSH.minIntervalSeconds).toBe(true)
	end)

	it("quietly end when time runs out, with nothing taken away", function()
		local state = Rush.new(1, 0)
		local made, at = offer(state, { glowglass = 1 }, 50)
		expect(Rush.step(state, at + RUSH.durationSeconds - 1, true, {}, 50)).toBe(nil)
		local missed = assert(Rush.step(state, at + RUSH.durationSeconds, true, {}, 50))
		expect(missed.kind).toBe("Missed")
		expect(missed.offer).toBe(made)
		expect(state.active).toBe(nil)
		expect(Rush.count(state, sold("glowglass", 1000))).toBe(nil)
	end)

	it("can be offered on demand, but not while one is under way", function()
		local state = Rush.new(1, 0)
		local change = assert(Rush.force(state, 5, { sunstone_ore = 1 }, 3))
		expect(change.kind).toBe("Offered")
		expect(Rush.force(state, 6, { sunstone_ore = 1 }, 3)).toBe(nil)
	end)
end)

describe("measuring what a factory sells", function()
	it("averages the items a second over the last minute", function()
		local tally = Rush.newTally(0)
		for second = 0, 119 do
			Rush.tally(tally, second, sold("sunstone_bar", 2))
			if second % 2 == 0 then
				Rush.tally(tally, second + 0.5, sold("sunstone_ore", 1))
			end
		end
		local rates = Rush.rates(tally, 119.5, 0)
		expect(rates.sunstone_bar).toBe(2)
		expect(rates.sunstone_ore).toBe(0.5)
	end)

	it("counts only the time since the factory was new", function()
		local tally = Rush.newTally(100)
		for second = 100, 109 do
			Rush.tally(tally, second, sold("glowglass", 3))
		end
		expect(Rush.rates(tally, 109, 100).glowglass).toBe(3)
	end)

	it("forgets what is older than a minute", function()
		local tally = Rush.newTally(0)
		Rush.tally(tally, 0, sold("glowglass", 600))
		expect(Rush.rates(tally, 30, 0).glowglass).toBe(600 / 31)
		expect(Rush.rates(tally, 200, 0).glowglass).toBe(nil)
	end)
end)
