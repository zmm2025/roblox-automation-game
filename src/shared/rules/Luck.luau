--!strict
-- When a plot's rare variants turn up. Each has a countdown of its own.

local Content = require("../content/Content")
local Hash = require("../sim/Hash")

export type Countdown = {
	variant: string,
	mean: number,
	-- How many times it has been set.
	draws: number,
	-- Seconds left, at normal luck. 0 while it waits for a drill.
	left: number,
}

export type Clock = {
	seed: number,
	-- Where the server gets its random numbers, of 32 bits each. Without it they come from the seed: the same every time.
	fresh: (() -> number)?,
	countdowns: { Countdown },
	picks: number,
}

export type Sources = {
	-- Codex entries found, claimed or not. Pass 0 until the Codex's luck is unlocked.
	codexEntries: number?,
	-- Friends in the server.
	friends: number?,
	-- An event's multiplier. 1,000 is normal.
	eventPermille: number?,
}

local PICK = 0

local Luck = {}

-- How long a find the player was told of waits to be seen before its card shows without it.
Luck.UNSEEN_SECONDS = 6

local function waitOf(number: number, mean: number): number
	return -mean * math.log((number + 0.5) / 2 ^ 32)
end

-- A wait that averages `mean`, with the shorter ones likelier. The same seed and draw always give the same one.
function Luck.draw(seed: number, variantIndex: number, draw: number, mean: number): number
	return waitOf(Hash.list({ seed, variantIndex, draw }), mean)
end

-- With only a seed, a player could try every one there is until it fits the waits they had, and know those to come.
local function nextWait(clock: Clock, variantIndex: number, draw: number, mean: number): number
	local fresh = clock.fresh
	return if fresh then waitOf(fresh(), mean) else Luck.draw(clock.seed, variantIndex, draw, mean)
end

-- Waits have no memory, so nothing is lost by starting again each time a player joins, with a new seed.
function Luck.new(seed: number, fresh: (() -> number)?): Clock
	local clock: Clock = { seed = seed, fresh = fresh, countdowns = {}, picks = 0 }
	for index, variant in Content.variants do
		if variant.meanSeconds then
			table.insert(clock.countdowns, {
				variant = variant.id,
				mean = variant.meanSeconds,
				draws = 1,
				left = nextWait(clock, index, 1, variant.meanSeconds),
			})
		end
	end
	return clock
end

-- How many times likelier variants are, in permille.
function Luck.permille(sources: Sources): number
	local tuning = Content.tuning
	local codex = (sources.codexEntries or 0) // tuning.codexLuck.entries * tuning.codexLuck.permille
	local friends = math.min((sources.friends or 0) * tuning.friendLuckPermille, tuning.friendLuckMaxPermille)
	return (1000 + codex + friends) * (sources.eventPermille or 1000) // 1000
end

-- Runs the countdowns. Returns the variants that are due, each to go on a drill's next item. One that comes due while
-- no drill is active is held until one is.
function Luck.step(clock: Clock, seconds: number, luckPermille: number, hasActiveDrill: boolean): { string }
	local due: { string } = {}
	for _, countdown in clock.countdowns do
		countdown.left = math.max(0, countdown.left - seconds * luckPermille / 1000)
		if countdown.left == 0 and hasActiveDrill then
			table.insert(due, countdown.variant)
			countdown.draws += 1
			local index = assert(Luck.indexOf(countdown.variant))
			countdown.left = nextWait(clock, index, countdown.draws, countdown.mean)
		end
	end
	return due
end

function Luck.indexOf(variantId: string): number?
	for index, variant in Content.variants do
		if variant.id == variantId then
			return index
		end
	end
	return nil
end

-- Picks one of `count` drills for a variant that is due, from 1.
function Luck.pick(clock: Clock, count: number): number
	clock.picks += 1
	local fresh = clock.fresh
	return (if fresh then fresh() else Hash.list({ clock.seed, PICK, clock.picks })) % count + 1
end

return Luck
