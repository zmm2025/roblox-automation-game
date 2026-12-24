--!strict
-- What to say about Friend Boost, and when: one notice when it has gone up, and once ever, a tip that friends help, for
-- a player who has none here. Pure, so the tests run it under Lune:
--   local news = FriendNews.new()
--   FriendNews.hear(news, 100, "Nova", os.clock())
--   FriendNews.due(news, os.clock())            --> 100, "Nova" once SETTLE_SECONDS have passed

export type News = {
	-- The boost now, in permille, and as much of it as the player knows of.
	boost: number,
	known: number,
	-- Who came since the last notice, and whether anyone did whose name isn't known.
	names: { string },
	unnamed: boolean,
	-- When to say so.
	at: number?,
	-- Since when nothing else has been going on, for the tip.
	quietSince: number?,
}

local FriendNews = {}

-- Friends are looked up one by one, so a player who joins several hears of them all in one notice.
FriendNews.SETTLE_SECONDS = 1.5
-- How long nothing else has to have been said before the tip, and the layer it waits for.
FriendNews.QUIET_SECONDS = 20
FriendNews.TIP_LAYER = 2

function FriendNews.new(): News
	return { boost = 0, known = 0, names = {}, unnamed = false, at = nil, quietSince = nil }
end

local function clear(news: News)
	news.known = news.boost
	news.names = {}
	news.unnamed = false
	news.at = nil
end

-- The server said what the boost is now, and who came if it went up for one friend.
function FriendNews.hear(news: News, permille: number, friend: string?, now: number)
	local before = news.boost
	news.boost = permille
	if permille > before then
		if friend then
			table.insert(news.names, friend)
		else
			news.unnamed = true
		end
		news.at = news.at or now + FriendNews.SETTLE_SECONDS
	elseif permille < before then
		if permille <= news.known then
			clear(news)
		else
			-- One of those who just came has gone again, and there is no telling who.
			news.unnamed = true
		end
	end
end

-- What to say now, if anything: how much the boost went up, in permille, and who came if it was one friend.
function FriendNews.due(news: News, now: number): (number?, string?)
	if news.at == nil or now < news.at then
		return nil, nil
	end
	local rise = news.boost - news.known
	local name = if #news.names == 1 and not news.unnamed then news.names[1] else nil
	clear(news)
	return rise, name
end

-- Whether to give the tip now. `isQuiet` is whether nothing else is being said or done.
function FriendNews.tipDue(news: News, layer: number, isQuiet: boolean, now: number): boolean
	if news.boost > 0 or layer < FriendNews.TIP_LAYER or not isQuiet then
		news.quietSince = nil
		return false
	end
	local since = news.quietSince or now
	news.quietSince = since
	return now - since >= FriendNews.QUIET_SECONDS
end

return FriendNews
