--!strict
-- Rush Quests: every few minutes, a timed quest to sell more of something the player's factory already makes, for cash
-- and Sparks. Missing one costs nothing. Times are in seconds on any clock that only goes up.

local Content = require("../content/Content")
local Hash = require("../sim/Hash")
local Lookup = require("./Lookup")
local Progress = require("./Progress")
local Types = require("../sim/Types")

export type Offer = {
	-- How many have been offered, counting this one.
	number: number,
	item: string,
	count: number,
	sold: number,
	endsAt: number,
	-- What it pays, fixed when it is offered.
	cash: number,
	sparks: number,
}

export type State = {
	seed: number,
	count: number,
	nextAt: number,
	active: Offer?,
}

export type Change =
	{ kind: "Offered", offer: Offer }
	| { kind: "Progress", offer: Offer }
	| { kind: "Won", offer: Offer }
	| { kind: "Missed", offer: Offer }

-- What a factory has sold lately, one second at a time.
export type Tally = {
	-- The second being counted.
	second: number,
	-- Items sold in each of the last seconds, by item, in a ring.
	seconds: { { [string]: number } },
}

local WAIT_ROLL = 1

local Rush = {}

local function tuning()
	return Content.events.rush
end

-- The wait before the `number`th one is offered.
function Rush.interval(seed: number, number: number): number
	local rush = tuning()
	local spread = rush.maxIntervalSeconds - rush.minIntervalSeconds
	return rush.minIntervalSeconds + Hash.list({ seed, WAIT_ROLL, number }) % (spread + 1)
end

-- For a player who has just joined.
function Rush.new(seed: number, now: number): State
	return { seed = seed, count = 0, nextAt = now + math.max(tuning().firstSeconds, Rush.interval(seed, 1)) }
end

-- How many to ask for, at a factory's pace of `perSecond`: a little more than it would sell in the time, rounded up to a
-- tidy number.
function Rush.countFor(perSecond: number): number
	local rush = tuning()
	local wanted = math.ceil(perSecond * rush.durationSeconds * rush.pushPermille / 1000)
	local step = if wanted >= 200 then 10 elseif wanted >= 40 then 5 else 1
	return math.max(rush.leastCount, math.ceil(wanted / step) * step)
end

-- Whether a factory's pace can be measured for a Rush Quest: not while an overcharge or an event has it running fast, nor
-- until it has run as usual for as long as the pace is measured over. `boostedUntil` is when its last boost ended.
function Rush.settled(now: number, boostedUntil: number): boolean
	return now >= boostedUntil + tuning().measureSeconds
end

-- What to ask for, from how many of each item a second the factory sells: the one that earns it most. Nil if it sells
-- nothing.
function Rush.pick(rates: { [string]: number }): (string?, number)
	local best: string?, bestCash, bestRate = nil, 0, 0
	for item, rate in rates do
		local cash = rate * Lookup.items[item].value
		-- A tie goes to the first by name, so that it doesn't depend on the order of the table.
		if cash > bestCash or cash == bestCash and best ~= nil and item < best then
			best, bestCash, bestRate = item, cash, rate
		end
	end
	return best, bestRate
end

-- Offers one when it is due and can be, and ends one whose time is up. `canOffer` is false while the guide is busy.
-- `rates` is what the factory sells a second of each item, and `income` its cash a second. Call it at least once a second.
function Rush.step(state: State, now: number, canOffer: boolean, rates: { [string]: number }, income: number): Change?
	local rush = tuning()
	local active = state.active
	if active then
		if now < active.endsAt then
			return nil
		end
		state.active = nil
		state.nextAt = now + Rush.interval(state.seed, state.count + 1)
		return { kind = "Missed", offer = active }
	elseif now < state.nextAt then
		return nil
	end
	local item, rate = Rush.pick(rates)
	if not canOffer or item == nil then
		state.nextAt = now + rush.retrySeconds
		return nil
	end
	state.count += 1
	local reward = Progress.rushReward(income)
	local offer: Offer = {
		number = state.count,
		item = item,
		count = Rush.countFor(rate),
		sold = 0,
		endsAt = now + rush.durationSeconds,
		cash = reward.cash,
		sparks = reward.sparks,
	}
	state.active = offer
	return { kind = "Offered", offer = offer }
end

-- Offers one now, for testing, unless one is under way.
function Rush.force(state: State, now: number, rates: { [string]: number }, income: number): Change?
	if state.active then
		return nil
	end
	state.nextAt = now
	return Rush.step(state, now, true, rates, income)
end

-- Counts what was sold, by belt or by hand, towards the one under way. Any variant counts.
function Rush.count(state: State, sold: Types.Counts): Change?
	local active = state.active
	local variants = active and sold[active.item]
	if active == nil or variants == nil then
		return nil
	end
	for _, count in variants do
		active.sold += count
	end
	if active.sold < active.count then
		return { kind = "Progress", offer = active }
	end
	active.sold = active.count
	state.active = nil
	state.nextAt = active.endsAt + Rush.interval(state.seed, state.count + 1)
	return { kind = "Won", offer = active }
end

-- What the factory sells ---------------------------------------------------------------------------------------------

function Rush.newTally(now: number): Tally
	return { second = math.floor(now), seconds = {} }
end

-- Moves on to the second `now` is in, forgetting what is older than the measure.
local function moveTo(tally: Tally, now: number)
	local second = math.floor(now)
	local keep = tuning().measureSeconds
	for passed = math.max(tally.second + 1, second - keep), second do
		tally.seconds[passed % keep + 1] = {}
	end
	tally.second = math.max(tally.second, second)
end

-- Notes what the factory sold just now.
function Rush.tally(tally: Tally, now: number, sold: Types.Counts)
	moveTo(tally, now)
	local bucket = tally.seconds[tally.second % tuning().measureSeconds + 1]
	if bucket == nil then
		bucket = {}
		tally.seconds[tally.second % tuning().measureSeconds + 1] = bucket
	end
	for item, variants in sold do
		for _, count in variants do
			bucket[item] = (bucket[item] or 0) + count
		end
	end
end

-- Items a second of each, over the measure. It counts only the seconds since `since`, as the factory may be newer.
function Rush.rates(tally: Tally, now: number, since: number): { [string]: number }
	moveTo(tally, now)
	local keep = tuning().measureSeconds
	local window = math.clamp(math.floor(now) - math.floor(since) + 1, 1, keep)
	local totals: { [string]: number } = {}
	for ago = 0, window - 1 do
		local bucket: { [string]: number } = tally.seconds[(tally.second - ago) % keep + 1] or {}
		for item, count in bucket do
			totals[item] = (totals[item] or 0) + count
		end
	end
	for item, count in totals do
		totals[item] = count / window
	end
	return totals
end

return Rush
