--!strict
-- Turns what a plot sells into cash, and measures how fast it earns.

local Content = require("../content/Content")
local Lookup = require("./Lookup")
local Types = require("../sim/Types")
local Upgrades = require("./Upgrades")

-- Plain data, to be saved as it is. The amounts are always whole.
export type State = {
	cash: number,
	-- All the cash ever earned, for a Recore.
	lifetime: number,
	sparks: number,
	shards: number,
	-- Cash earned but not paid yet, in thousandths.
	carry: number,
}

export type Boosts = {
	-- Friends in the server.
	friends: number?,
	-- An event's multiplier. 1,000 is normal.
	eventPermille: number?,
	-- The plot's upgrades, for Core Boost.
	levels: Upgrades.Levels?,
}

-- How fast a plot earns, as two rings of buckets: one second each for the last minute, and ten seconds each for the
-- last ten.
export type Rate = {
	startedAt: number,
	-- The second being counted.
	second: number,
	seconds: { number },
	tens: { number },
	-- Seconds in each of `tens` that count towards an average.
	counted: { number },
	-- What the plot would sell for: now, and the most it would have during each of `tens`. See Wallet.standing.
	worth: number?,
	tops: { number },
	-- What the plot has made since something on it was last sold, less what its belts have sold since. Endless before
	-- that. See Wallet.madeSince.
	made: number,
}

local SECONDS = 60
local TENS = 60
local LIVE_SECONDS = 10
local SHORT_TENS = 12

local Wallet = {}

function Wallet.new(): State
	return { cash = Content.tuning.startingCash, lifetime = 0, sparks = 0, shards = 0, carry = 0 }
end

-- The multiplier that always applies, in permille: Core Shards and Core Boost.
function Wallet.lastingPermille(shards: number, levels: Upgrades.Levels?): number
	local fromShards = 1000 + shards * Content.tuning.shardBonusPermille
	return if levels then fromShards * Upgrades.salePermille(levels) // 1000 else fromShards
end

-- Friend Boost: what that many friends in the server add to a sale, in permille.
function Wallet.friendPermille(friends: number): number
	local tuning = Content.tuning
	return math.min(friends * tuning.friendBoostPermille, tuning.friendBoostMaxPermille)
end

-- Everything on top of that, in permille: friends and events.
function Wallet.passingPermille(boosts: Boosts): number
	return (1000 + Wallet.friendPermille(boosts.friends or 0)) * (boosts.eventPermille or 1000) // 1000
end

-- What items are worth with their variants, and without. Before any multipliers.
function Wallet.value(soldCounts: Types.Counts): (number, number)
	local full, plain = 0, 0
	for itemId, variants in soldCounts do
		local value = Lookup.items[itemId].value
		for variantId, count in variants do
			full += value * Lookup.variants[variantId].multiplier * count
			plain += value * count
		end
	end
	return full, plain
end

-- Pays for items sold, by belt or by hand. Returns the cash paid, and the steady part of it that belongs in the rate,
-- which leaves out variants, friends and events. Fractions are carried over to the next sale.
function Wallet.earn(wallet: State, soldCounts: Types.Counts, boosts: Boosts?): (number, number)
	local full, plain = Wallet.value(soldCounts)
	if full == 0 then
		return 0, 0
	end
	local lasting = Wallet.lastingPermille(wallet.shards, boosts and boosts.levels)
	local permille = lasting * Wallet.passingPermille(boosts or {}) // 1000
	-- All whole numbers, so nothing is lost.
	local thousandths = full * permille + wallet.carry
	local paid = thousandths // 1000
	wallet.carry = thousandths % 1000
	Wallet.add(wallet, paid)
	return paid, plain * lasting / 1000
end

-- Adds cash that isn't from a sale, such as a reward. It must be whole.
function Wallet.add(wallet: State, amount: number)
	wallet.cash += amount
	wallet.lifetime += amount
end

-- Gives cash back for a building. It was counted when it was earned.
function Wallet.giveBack(wallet: State, amount: number)
	wallet.cash += amount
end

-- Pays a price, if there is enough. Returns whether it did.
function Wallet.spend(wallet: State, price: Upgrades.Price): boolean
	if price.currency == "cash" then
		if wallet.cash < price.amount then
			return false
		end
		wallet.cash -= price.amount
	else
		if wallet.sparks < price.amount then
			return false
		end
		wallet.sparks -= price.amount
	end
	return true
end

-- Rates -----------------------------------------------------------------------------------------------------------

-- `now` is in seconds, from any clock that only goes up. `before` and `covers` are Wallet.carried of the last visit. It
-- counts as that many seconds before this one (the whole ten minutes, without `covers`), so that a short visit doesn't
-- undo it.
function Wallet.newRate(now: number, before: number?, covers: number?): Rate
	local rate: Rate = {
		startedAt = now,
		second = math.floor(now),
		seconds = table.create(SECONDS, 0),
		tens = table.create(TENS, 0),
		counted = table.create(TENS, 0),
		worth = nil,
		tops = table.create(TENS, 0),
		made = math.huge,
	}
	if before and before > 0 then
		local newest = rate.second // 10
		local left = covers or 10 * TENS
		-- The newest one is this visit's.
		for ago = 1, TENS - 1 do
			local slot = (newest - ago) % TENS + 1
			local seconds = math.clamp(left, 0, 10)
			rate.tens[slot] = before * seconds
			rate.counted[slot] = seconds
			left -= seconds
		end
	end
	return rate
end

-- Moves on to the second `now` is in, emptying the buckets it passes.
local function moveTo(rate: Rate, now: number)
	local second = math.floor(now)
	-- Further back than this, every bucket is out of date.
	for passed = math.max(rate.second + 1, second - 10 * TENS), second do
		rate.seconds[passed % SECONDS + 1] = 0
		if passed % 10 == 0 then
			local slot = passed // 10 % TENS + 1
			rate.tens[slot] = 0
			rate.counted[slot] = 0
			rate.tops[slot] = rate.worth or 0
		end
	end
	rate.second = math.max(rate.second, second)
end

-- Notes what everything on the plot would sell for now, or 0 if nothing on it can earn. What the plot earned counts
-- towards the offline rate in full only while at least as much stands as when it was earned, and otherwise in proportion.
-- The first call says what the last visit's rate was earned with, too. If that is nothing, the rate is dropped.
function Wallet.standing(rate: Rate, now: number, worth: number)
	moveTo(rate, now)
	if rate.worth == nil then
		for slot in rate.tops do
			rate.tops[slot] = worth
			if worth == 0 then
				rate.tens[slot] = 0
				rate.counted[slot] = 0
			end
		end
	elseif worth < rate.worth then
		rate.made = 0
	end
	rate.worth = worth
	local slot = rate.second // 10 % TENS + 1
	rate.tops[slot] = math.max(rate.tops[slot], worth)
end

-- How much of what the belts have just sold the plot has made since something on it was last sold: 1 is all of it. Belts
-- are free, so the goods on them go on selling when all that made them is gone. Call it for everything made and sold.
function Wallet.madeSince(rate: Rate, produced: Types.Counts, soldCounts: Types.Counts): number
	local _, made = Wallet.value(produced)
	local _, sold = Wallet.value(soldCounts)
	rate.made += made
	local share = if sold > rate.made then rate.made / sold else 1
	rate.made = math.max(rate.made - sold, 0)
	return share
end

-- Notes what a plot's belts earned in a stretch of time that ends now: the steady part that Wallet.earn returns. While
-- a Hyper Vein overcharges a floor, pass `boosted` to leave the time out of the offline rate. `share` is how much of the
-- amount counts towards that rate, if not all. Call it even when the plot earned nothing, at least once a second, so that
-- idle time counts.
function Wallet.record(rate: Rate, now: number, amount: number, elapsed: number, boosted: boolean?, share: number?)
	moveTo(rate, now)
	local second = rate.second
	rate.seconds[second % SECONDS + 1] += amount
	if not boosted then
		local slot = second // 10 % TENS + 1
		rate.tens[slot] += amount * (share or 1)
		rate.counted[slot] += elapsed
	end
end

-- The HUD's cash per second: the mean of the last ten whole seconds.
function Wallet.liveRate(rate: Rate, now: number): number
	moveTo(rate, now)
	local window = math.min(LIVE_SECONDS, rate.second - math.floor(rate.startedAt))
	if window <= 0 then
		return 0
	end
	local total = 0
	for ago = 1, window do
		total += rate.seconds[(rate.second - ago) % SECONDS + 1]
	end
	return total / window
end

-- The part of one of `tens` that counts, by how much of what earned it still stands.
local function standingTen(rate: Rate, slot: number): number
	local earned, worth, top = rate.tens[slot], rate.worth, rate.tops[slot]
	return if worth and worth < top then earned * worth / top else earned
end

-- Returns the seconds it covers, too.
local function meanOfTens(rate: Rate, count: number): (number, number)
	local total, time = 0, 0
	local newest = rate.second // 10
	for ago = 0, count - 1 do
		local slot = (newest - ago) % TENS + 1
		total += standingTen(rate, slot)
		time += rate.counted[slot]
	end
	-- Not over less time than this, or a plot's first sale would look like a fortune.
	return if time > 0 then total / math.max(time, LIVE_SECONDS) else 0, time
end

-- The mean of the last ten minutes, for the next visit to start from, and how many seconds there were to measure. Not the
-- offlineRate: that can be a few times the mean, and the next visit's could then be a few times that.
function Wallet.offlineMean(rate: Rate, now: number): (number, number)
	moveTo(rate, now)
	return meanOfTens(rate, TENS)
end

-- The rate to save when a player leaves: the mean of the last two minutes or of the last ten, whichever is more, up to
-- a limit over the ten. See Tuning.vault. Selling lowers them all, and putting back as much raises them again: see
-- Wallet.standing.
function Wallet.offlineRate(rate: Rate, now: number): number
	local long = Wallet.offlineMean(rate, now)
	local most = long * Content.tuning.vault.mostOfLongPermille / 1000
	local short = meanOfTens(rate, SHORT_TENS)
	return math.max(long, math.min(short, most))
end

-- What the next visit starts from, by what the last one saved: the mean, and the seconds it covers. But if the rate can't
-- have come from that mean, a server from before the mean was kept has saved since, and only the rate is right.
function Wallet.carried(offlineRate: number, offlineMean: number?, offlineSeconds: number?): (number, number?)
	local most = Content.tuning.vault.mostOfLongPermille / 1000
	-- With room for what a data store rounds off.
	if offlineMean and offlineMean <= offlineRate * 1.001 and offlineRate <= offlineMean * most * 1.001 then
		return offlineMean, offlineSeconds
	end
	return offlineRate, nil
end

-- What the Offline Vault pays for time away.
function Wallet.offlinePay(offlineRate: number, awaySeconds: number, levels: Upgrades.Levels): number
	local permille, capHours = Upgrades.vault(levels)
	local seconds = math.clamp(awaySeconds, 0, capHours * 3600)
	return math.floor(offlineRate * seconds * permille / 1000)
end

return Wallet
