--!strict
-- A rate limit that allows short bursts.

local TokenBucket = {}
TokenBucket.__index = TokenBucket

export type TokenBucket = typeof(setmetatable(
	{} :: {
		burst: number,
		perSecond: number,
		tokens: number,
		filledAt: number,
	},
	TokenBucket
))

-- `now` is in seconds, on any clock that only goes up.
function TokenBucket.new(limit: { burst: number, perSecond: number }, now: number): TokenBucket
	return setmetatable({
		burst = limit.burst,
		perSecond = limit.perSecond,
		tokens = limit.burst,
		filledAt = now,
	}, TokenBucket)
end

-- Uses up one token. False when there are none left.
function TokenBucket.take(self: TokenBucket, now: number): boolean
	local gained = math.max(now - self.filledAt, 0) * self.perSecond
	self.tokens = math.min(self.tokens + gained, self.burst)
	self.filledAt = now
	if self.tokens < 1 then
		return false
	end
	self.tokens -= 1
	return true
end

return TokenBucket
