--!strict
-- Rush Quests: every few minutes, a timed quest to sell more of something the player's factory already makes, for cash
-- and Sparks. Missing one costs nothing. Times are in seconds on any clock that only goes up.
--
-- One only asks for what the factory makes steadily, so that the player can aim for it: something it sold in every part
-- of the last minute. Gems come out of Geodes at random, so they are only ever asked for as "any Gem" (the item
-- `Rush.ANY_GEM`). One ends when its time is up, at a Recore, and once the factory has sold none of it for a minute,
-- when it can no longer be made.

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

-- What a Rush Quest asks for when it wants any Gem.
Rush.ANY_GEM = "gem"

-- What a sale counts as: its item, or any Gem for a gem.
function Rush.key(item: string): string
	local def = Lookup.items[item]
	return if def and def.kind == "gem" then Rush.ANY_GEM else item
end

-- What one of something is worth, to choose what earns a factory most. Any Gem is valued as the least gem, the one
-- Crackers mostly give.
local leastGem: number? = nil
function Rush.valueOf(key: string): number
	if key == Rush.ANY_GEM then
		if leastGem == nil then
			local least = math.huge
			for _, item in Content.items do
				if item.kind == "gem" then
					least = math.min(least, item.value)
				end
			end
			leastGem = least
		end
		return leastGem :: number
	end
	return Lookup.items[key].value
end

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

-- What to ask for, from how many of each item a second the factory sells steadily: the one that earns it most. Nil if
-- it sells nothing.
function Rush.pick(rates: { [string]: number }): (string?, number)
	local best: string?, bestCash, bestRate = nil, 0, 0
	for item, rate in rates do
		local cash = rate * Rush.valueOf(item)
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

-- Ends the one under way now, as missed: at a Recore, or once its item can no longer be made.
function Rush.drop(state: State, now: number): Change?
	local active = state.active
	if active == nil then
		return nil
	end
	state.active = nil
	state.nextAt = now + Rush.interval(state.seed, state.count + 1)
	return { kind = "Missed", offer = active }
end

-- Whether the one under way asks for something the factory can no longer make: it has run for a minute, and the factory
-- has sold none of it in the last minute. `selling` is what Rush.selling gives.
function Rush.stalled(state: State, now: number, selling: { [string]: boolean }): boolean
	local active = state.active
	if active == nil then
		return false
	end
	local startedAt = active.endsAt - tuning().durationSeconds
	return now - startedAt >= tuning().measureSeconds and not selling[active.item]
end

-- Offers one now, for testing, unless one is under way.
function Rush.force(state: State, now: number, rates: { [string]: number }, income: number): Change?
	if state.active then
		return nil
	end
	state.nextAt = now
	return Rush.step(state, now, true, rates, income)
end

-- Counts what was sold, by belt or by hand, towards the one under way. Any variant counts, and any gem for any Gem.
function Rush.count(state: State, sold: Types.Counts): Change?
	local active = state.active
	if active == nil then
		return nil
	end
	local counted = false
	for item, variants in sold do
		if Rush.key(item) == active.item then
			counted = true
			for _, count in variants do
				active.sold += count
			end
		end
	end
	if not counted then
		return nil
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
		local key = Rush.key(item)
		for _, count in variants do
			bucket[key] = (bucket[key] or 0) + count
		end
	end
end

-- Items a second of each, over the measure, with gems together as any Gem. It counts only the seconds since `since`, as
-- the factory may be newer. With `steady`, only what was sold in every part of that time (see `steadyParts`): what the
-- factory makes all the time, not what it sold once by chance.
function Rush.rates(tally: Tally, now: number, since: number, steady: boolean?): { [string]: number }
	moveTo(tally, now)
	local keep = tuning().measureSeconds
	local window = math.clamp(math.floor(now) - math.floor(since) + 1, 1, keep)
	local parts = math.min(tuning().steadyParts, window)
	local totals: { [string]: number } = {}
	local seenIn: { [string]: { [number]: boolean } } = {}
	for ago = 0, window - 1 do
		local bucket: { [string]: number } = tally.seconds[(tally.second - ago) % keep + 1] or {}
		local part = ago * parts // window
		for item, count in bucket do
			totals[item] = (totals[item] or 0) + count
			local seen = seenIn[item] or {}
			seenIn[item] = seen
			seen[part] = true
		end
	end
	for item, count in totals do
		local steadily = true
		if steady then
			for part = 0, parts - 1 do
				steadily = steadily and seenIn[item][part] == true
			end
		end
		totals[item] = if steadily then count / window else nil :: any
	end
	return totals
end

-- What the factory has sold any of in the last minute, with gems together as any Gem.
function Rush.selling(tally: Tally, now: number): { [string]: boolean }
	moveTo(tally, now)
	local selling: { [string]: boolean } = {}
	for _, bucket in tally.seconds do
		for item in bucket do
			selling[item] = true
		end
	end
	return selling
end

return Rush
