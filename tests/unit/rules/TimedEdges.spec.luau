--!strict
-- The edges of what runs on a clock: Rush Quests, server events and rare-variant luck.

local Content = require("../../../src/shared/content/Content")
local Lookup = require("../../../src/shared/rules/Lookup")
local Luck = require("../../../src/shared/rules/Luck")
local Rush = require("../../../src/shared/rules/Rush")
local Schedule = require("../../../src/shared/rules/Schedule")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local RUSH = Content.events.rush
local PLAIN = Lookup.PLAIN

local function pack(...: any): { any }
	return { ... }
end

-- A list of anything, which a table literal of mixed types can't be.
local function list(...: any): { any }
	return { ... }
end

describe("Rush", function()
	describe("key", function()
		it("is any Gem for every gem, and the item for anything else", function()
			expect(Rush.key("gem_common")).toBe(Rush.ANY_GEM)
			expect(Rush.key("gem_secret")).toBe(Rush.ANY_GEM)
			expect(Rush.key("geode")).toBe("geode")
			expect(Rush.key("sunstone_ore")).toBe("sunstone_ore")
		end)

		it("keeps an id that isn't in the game as it is", function()
			expect(Rush.key("nothing")).toBe("nothing")
		end)
	end)

	describe("valueOf", function()
		it("values any Gem as the least gem", function()
			local least = math.huge
			for _, item in Content.items do
				if item.kind == "gem" then
					least = math.min(least, item.value)
				end
			end
			expect(Rush.valueOf(Rush.ANY_GEM)).toBe(least)
			expect(Rush.valueOf(Rush.ANY_GEM)).toBe(least)
		end)

		it("values an item at what it sells for", function()
			expect(Rush.valueOf("sunstone_bar")).toBe(Lookup.items.sunstone_bar.value)
		end)
	end)

	describe("interval", function()
		it("stays between the shortest and longest wait, the same for the same seed", function()
			for number = 1, 200 do
				local wait = Rush.interval(9, number)
				expect(wait >= RUSH.minIntervalSeconds and wait <= RUSH.maxIntervalSeconds).toBe(true)
				expect(wait % 1).toBe(0)
				expect(Rush.interval(9, number)).toBe(wait)
			end
		end)
	end)

	describe("new", function()
		it("never offers one sooner than the first wait", function()
			for seed = 1, 50 do
				local state = Rush.new(seed, 1_000)
				expect(state.nextAt - 1_000 >= RUSH.firstSeconds).toBe(true)
				expect(state.count).toBe(0)
			end
		end)
	end)

	describe("countFor", function()
		it("asks for the least count from a factory that sells nothing or very little", function()
			expect(Rush.countFor(0)).toBe(RUSH.leastCount)
			expect(Rush.countFor(0.01)).toBe(RUSH.leastCount)
		end)

		it("rounds up to ones under 40, fives under 200 and tens from there", function()
			-- 171 seconds' worth of sales at these paces: 18, 171 and 342.
			expect(Rush.countFor(0.1)).toBe(18)
			expect(Rush.countFor(1)).toBe(175)
			expect(Rush.countFor(2)).toBe(350)
		end)

		it("is always a tidy number of at least the least count", function()
			for tenths = 0, 400 do
				local count = Rush.countFor(tenths / 10)
				local step = if count >= 200 then 10 elseif count >= 40 then 5 else 1
				expect(count >= RUSH.leastCount and count % step == 0).toBe(true)
			end
		end)
	end)

	describe("settled", function()
		it("settles exactly the measure after a boost ends, and not a moment before", function()
			expect(Rush.settled(100 + RUSH.measureSeconds, 100)).toBe(true)
			expect(Rush.settled(100 + RUSH.measureSeconds - 0.01, 100)).toBe(false)
		end)
	end)

	describe("pick", function()
		it("picks nothing from nothing, or from what earns nothing", function()
			expect(pack(Rush.pick({}))).toEqual(list(nil, 0))
			expect(pack(Rush.pick({ sunstone_ore = 0 }))).toEqual(list(nil, 0))
		end)

		it("gives a tie to the first by name", function()
			-- 4 ore at 2 earn the same as 1 bar at 8.
			local bar, ore = Lookup.items.sunstone_bar.value, Lookup.items.sunstone_ore.value
			expect(pack(Rush.pick({ sunstone_ore = bar / ore, sunstone_bar = 1 }))).toEqual(list("sunstone_bar", 1))
			expect(pack(Rush.pick({ sunstone_bar = 1, sunstone_ore = bar / ore }))).toEqual(list("sunstone_bar", 1))
		end)
	end)

	describe("step", function()
		local rates = { sunstone_bar = 1 }

		it("offers one exactly when it is due", function()
			local state = Rush.new(1, 0)
			expect(Rush.step(state, state.nextAt - 1, true, rates, 10)).toBe(nil)
			local change = Rush.step(state, state.nextAt, true, rates, 10)
			expect(change and change.kind).toBe("Offered")
		end)

		it("misses one exactly when its time is up", function()
			local state = Rush.new(1, 0)
			local offer = (Rush.step(state, state.nextAt, true, rates, 10) :: any).offer
			expect(Rush.step(state, offer.endsAt - 1, true, rates, 10)).toBe(nil)
			local change = Rush.step(state, offer.endsAt, true, rates, 10) :: any
			expect(change.kind).toBe("Missed")
			expect(state.active).toBe(nil)
			expect(state.nextAt).toBe(offer.endsAt + Rush.interval(1, 2))
		end)

		it("tries again a little later when it can't offer one", function()
			local state = Rush.new(1, 0)
			local due = state.nextAt
			expect(Rush.step(state, due, false, rates, 10)).toBe(nil)
			expect(state.nextAt).toBe(due + RUSH.retrySeconds)
			expect(Rush.step(state, state.nextAt, true, {}, 10)).toBe(nil)
			expect(state.nextAt).toBe(due + 2 * RUSH.retrySeconds)
			expect(state.count).toBe(0)
		end)
	end)

	describe("drop", function()
		it("does nothing with nothing under way", function()
			local state = Rush.new(1, 0)
			local due = state.nextAt
			expect(Rush.drop(state, 5)).toBe(nil)
			expect(state.nextAt).toBe(due)
		end)
	end)

	describe("stalled", function()
		local function offered(): Rush.State
			local state = Rush.new(1, 0)
			Rush.step(state, state.nextAt, true, { sunstone_bar = 1 }, 10)
			return state
		end

		it("is false with nothing under way", function()
			expect(Rush.stalled(Rush.new(1, 0), 10_000, {})).toBe(false)
		end)

		it("waits for a measure from the start before it says so", function()
			local state = offered()
			local start = (state.active :: Rush.Offer).endsAt - RUSH.durationSeconds
			expect(Rush.stalled(state, start + RUSH.measureSeconds - 1, {})).toBe(false)
			expect(Rush.stalled(state, start + RUSH.measureSeconds, {})).toBe(true)
			expect(Rush.stalled(state, start + RUSH.measureSeconds, { sunstone_bar = true })).toBe(false)
		end)
	end)

	describe("count", function()
		local function offered(): (Rush.State, Rush.Offer)
			local state = Rush.new(1, 0)
			Rush.step(state, state.nextAt, true, { sunstone_bar = 1 }, 10)
			return state, state.active :: Rush.Offer
		end

		it("is nil with nothing under way, or for a sale of something else", function()
			expect(Rush.count(Rush.new(1, 0), { sunstone_bar = { [PLAIN] = 1 } })).toBe(nil)
			local state, offer = offered()
			expect(Rush.count(state, { sunstone_ore = { [PLAIN] = 3 } })).toBe(nil)
			expect(offer.sold).toBe(0)
		end)

		it("is progress one short, and won at exactly the count", function()
			local state, offer = offered()
			local short = Rush.count(state, { sunstone_bar = { [PLAIN] = offer.count - 1 } }) :: any
			expect(short.kind).toBe("Progress")
			local won = Rush.count(state, { sunstone_bar = { shiny = 1 } }) :: any
			expect(won.kind).toBe("Won")
			expect(won.offer.sold).toBe(offer.count)
			expect(state.active).toBe(nil)
		end)

		it("never counts more than was asked for", function()
			local state, offer = offered()
			local won = Rush.count(state, { sunstone_bar = { [PLAIN] = offer.count * 3 } }) :: any
			expect(won.offer.sold).toBe(offer.count)
		end)
	end)

	describe("rates", function()
		it("measures over one second for a factory newer than now", function()
			local tally = Rush.newTally(100)
			Rush.tally(tally, 100, { sunstone_bar = { [PLAIN] = 4 } })
			expect(Rush.rates(tally, 100, 200)).toEqual({ sunstone_bar = 4 })
		end)

		it("is empty for a factory that has sold nothing", function()
			expect(Rush.rates(Rush.newTally(0), 30, 0)).toEqual({})
			expect(Rush.selling(Rush.newTally(0), 30)).toEqual({})
		end)

		it("puts a sale on a clock that went back in the second it is on", function()
			local tally = Rush.newTally(50)
			Rush.tally(tally, 49, { sunstone_bar = { [PLAIN] = 2 } })
			expect(Rush.rates(tally, 50, 50)).toEqual({ sunstone_bar = 2 })
		end)
	end)
end)

describe("Schedule", function()
	local SERVER = Content.events.server

	it("knows every kind, and nothing else", function()
		for _, kind in SERVER.kinds do
			expect(Schedule.kindOf(kind.id)).toBe(kind)
		end
		expect(Schedule.kindOf("nothing")).toBe(nil)
	end)

	describe("pick", function()
		it("never picks the last one, and picks each of the others", function()
			for _, last in SERVER.kinds do
				local seen: { [string]: boolean } = {}
				for number = 1, 200 do
					local id = Schedule.pick(3, number, last.id)
					expect(id ~= last.id).toBe(true)
					seen[id] = true
				end
				local count = 0
				for _ in seen do
					count += 1
				end
				expect(count).toBe(#SERVER.kinds - 1)
			end
		end)

		it("picks from every kind with none before", function()
			expect(Schedule.kindOf(Schedule.pick(3, 1, nil)) ~= nil).toBe(true)
		end)
	end)

	describe("length", function()
		it("stays within its kind's shortest and longest", function()
			for _, kind in SERVER.kinds do
				for number = 1, 100 do
					local seconds = Schedule.length(5, number, kind.id)
					expect(seconds >= kind.minSeconds and seconds <= kind.maxSeconds).toBe(true)
				end
			end
		end)

		it("refuses a kind that isn't in the game", function()
			expect(function()
				Schedule.length(5, 1, "nothing")
			end).toThrow("no event called nothing")
		end)
	end)

	describe("step", function()
		it("starts one exactly when due and ends it exactly when its time is up", function()
			local state = Schedule.new(1, 0)
			expect(Schedule.step(state, SERVER.firstSeconds - 1)).toBe(nil)
			local started = Schedule.step(state, SERVER.firstSeconds) :: any
			expect(started.kind).toBe("Started")
			local endsAt = started.running.endsAt
			expect(Schedule.step(state, endsAt - 1)).toBe(nil)
			expect((Schedule.step(state, endsAt) :: any).kind).toBe("Ended")
		end)
	end)

	describe("endNow", function()
		it("does nothing with nothing running", function()
			expect(Schedule.endNow(Schedule.new(1, 0), 10)).toBe(nil)
		end)

		it("never ends one later than it would have", function()
			local state = Schedule.new(1, 0)
			local started = (Schedule.force(state, 0, "goldRush")[1] :: any).running
			local ended = Schedule.endNow(state, started.endsAt + 500) :: any
			expect(ended.running.endsAt).toBe(started.endsAt)
		end)
	end)

	describe("secondsLeft and isNear", function()
		it("never counts down past 0", function()
			local state = Schedule.new(1, 0)
			expect(Schedule.secondsLeft(state, SERVER.firstSeconds + 50)).toBe(0)
		end)

		it("is near exactly so many seconds before, and not a second earlier", function()
			local state = Schedule.new(1, 0)
			expect(Schedule.isNear(state, SERVER.firstSeconds - 30, 30)).toBe(true)
			expect(Schedule.isNear(state, SERVER.firstSeconds - 31, 30)).toBe(false)
		end)

		it("is near while one is running", function()
			local state = Schedule.new(1, 0)
			Schedule.force(state, 0, "overdrive")
			expect(Schedule.isNear(state, 1, 0)).toBe(true)
		end)
	end)
end)

describe("Luck", function()
	describe("indexOf", function()
		it("finds every variant by its place in the content, and nothing else", function()
			for index, variant in Content.variants do
				expect(Luck.indexOf(variant.id)).toBe(index)
			end
			expect(Luck.indexOf("nothing")).toBe(nil)
		end)
	end)

	describe("permille", function()
		local tuning = Content.tuning

		it("adds Codex luck only for each whole step of entries", function()
			local step = tuning.codexLuck.entries
			expect(Luck.permille({ codexEntries = step - 1 })).toBe(1000)
			expect(Luck.permille({ codexEntries = step })).toBe(1000 + tuning.codexLuck.permille)
			expect(Luck.permille({ codexEntries = 2 * step + 1 })).toBe(1000 + 2 * tuning.codexLuck.permille)
		end)

		it("adds friends up to the most, exactly", function()
			local most = tuning.friendLuckMaxPermille // tuning.friendLuckPermille
			expect(Luck.permille({ friends = most })).toBe(1000 + tuning.friendLuckMaxPermille)
			expect(Luck.permille({ friends = most + 4 })).toBe(1000 + tuning.friendLuckMaxPermille)
		end)

		it("is nothing during an event of no luck", function()
			expect(Luck.permille({ eventPermille = 0, friends = 2 })).toBe(0)
		end)
	end)

	describe("pick", function()
		it("always picks the only drill there is", function()
			local clock = Luck.new(4)
			for _ = 1, 20 do
				expect(Luck.pick(clock, 1)).toBe(1)
			end
		end)

		it("picks within the count", function()
			local clock = Luck.new(4)
			for _ = 1, 200 do
				local picked = Luck.pick(clock, 3)
				expect(picked >= 1 and picked <= 3).toBe(true)
			end
		end)
	end)

	describe("step", function()
		it("brings nothing in no time, or with no luck", function()
			local clock = Luck.new(2)
			expect(Luck.step(clock, 0, 1000, true)).toEqual({})
			expect(Luck.step(clock, 1e9, 0, true)).toEqual({})
		end)

		it("brings each variant at most once a step, however long the step", function()
			local clock = Luck.new(2)
			local due = Luck.step(clock, 1e9, 1000, true)
			expect(#due).toBe(#clock.countdowns)
		end)

		it("draws a positive wait every time", function()
			for draw = 1, 500 do
				expect(Luck.draw(1, 2, draw, 100) > 0).toBe(true)
			end
		end)
	end)
end)
