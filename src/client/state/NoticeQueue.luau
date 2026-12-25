--!strict
-- Paces the toasts: one at a time, the rest waiting their turn. Saying the same thing again counts up on the one that
-- says it instead of adding another. Nothing is dropped: when more than a few are waiting, each one shows for less
-- time, so a busy minute never becomes a minute of pop-ups. A warning answers something the player just did, so it
-- goes next and cuts the one showing short. The same warning again and again, as when a player keeps pressing something
-- that is refused, is one notice that counts up and stays while they do. A notice can say how to tell whether it is
-- still true (`still`): one that isn't is never shown, and Store takes it down if it is up. Pure, so the tests run it
-- under Lune.
--   local queue = NoticeQueue.new()
--   NoticeQueue.add(queue, { text = "Bag full", tone = "warning" })
--   local notice = NoticeQueue.next(queue)

export type Notice = {
	id: number,
	text: string,
	tone: string,
	icon: string?,
	-- A rare find's variant, which gives it that variant's colour and size.
	variant: string?,
	-- How many times it has been said in a row.
	count: number,
	-- Its place in line with the cards that share the notices' place (see NoticeOrder).
	ticket: number,
	-- Whether what it says still holds, such as a quest that still waits to be claimed. Without one, it always does.
	still: Still?,
	-- How long it needs to be read, for one with more to read than most, whatever waits behind it. A warning still cuts
	-- it short.
	seconds: number?,
}

export type Still = () -> boolean

export type Queue = {
	showing: Notice?,
	waiting: { Notice },
	lastId: number,
	-- The last warning that has gone: how often it was said, and when it went.
	warned: { text: string, count: number, at: number }?,
}

-- What became of something added: it counted up on the one showing, or on one waiting; or it waits.
export type Added = "bumped" | "merged" | "queued"

local NoticeQueue = {}

-- Past this many waiting behind the one showing, each shows for QUICK_SECONDS.
NoticeQueue.MOST_WAITING = 3
-- How long one shows, in seconds: by itself, when others are waiting behind it, and when many are.
NoticeQueue.SECONDS = 2.8
NoticeQueue.BUSY_SECONDS = 1.7
NoticeQueue.QUICK_SECONDS = 1.1
-- How long a warning stays once it has been said again, whatever else waits but another warning, and how soon after it has gone the same one
-- counts as said again.
NoticeQueue.REPEAT_SECONDS = 4.5
NoticeQueue.AGAIN_SECONDS = 4
-- Between two.
NoticeQueue.GAP_SECONDS = 0.25
-- How long the one showing has left once a warning arrives.
NoticeQueue.CUT_SECONDS = 0.3

function NoticeQueue.new(): Queue
	return { showing = nil, waiting = {}, lastId = 0, warned = nil }
end

-- Whether what it says still holds.
function NoticeQueue.holds(notice: Notice): boolean
	return notice.still == nil or notice.still()
end

local function dropStale(queue: Queue)
	for index = #queue.waiting, 1, -1 do
		if not NoticeQueue.holds(queue.waiting[index]) then
			table.remove(queue.waiting, index)
		end
	end
end

-- Whether it answers something the player just did.
function NoticeQueue.urgent(notice: { tone: string }): boolean
	return notice.tone == "warning"
end

-- Adds something to say, at `now` in seconds. Also returns whether the one showing should be cut short for it.
function NoticeQueue.add(
	queue: Queue,
	said: {
		text: string,
		tone: string,
		icon: string?,
		variant: string?,
		ticket: number?,
		still: Still?,
		seconds: number?,
	},
	now: number?
): (Added, boolean)
	local showing = queue.showing
	if showing and showing.text == said.text then
		showing.count += 1
		showing.still = said.still
		return "bumped", false
	end
	for _, waiting in queue.waiting do
		if waiting.text == said.text then
			waiting.count += 1
			waiting.still = said.still
			return "merged", false
		end
	end
	queue.lastId += 1
	local notice: Notice = {
		id = queue.lastId,
		text = said.text,
		tone = said.tone,
		icon = said.icon,
		variant = said.variant,
		count = 1,
		ticket = said.ticket or queue.lastId,
		still = said.still,
		seconds = said.seconds,
	}
	local urgent = NoticeQueue.urgent(notice)
	if urgent then
		local warned = queue.warned
		if warned and now and warned.text == said.text and now - warned.at <= NoticeQueue.AGAIN_SECONDS then
			notice.count = warned.count + 1
		end
		-- Ahead of everything but other warnings.
		local at = 1
		while queue.waiting[at] and NoticeQueue.urgent(queue.waiting[at]) do
			at += 1
		end
		table.insert(queue.waiting, at, notice)
	else
		table.insert(queue.waiting, notice)
	end
	return "queued", urgent and showing ~= nil and not NoticeQueue.urgent(showing)
end

-- The next one to show that still holds, which becomes the one showing. Call it when nothing is.
function NoticeQueue.next(queue: Queue): Notice?
	dropStale(queue)
	queue.showing = table.remove(queue.waiting, 1)
	return queue.showing
end

-- The one showing steps aside for a warning while it can't be seen, such as under a card: it goes back to the front of
-- the line, behind the warnings, to have its full time later. Returns whether one was showing.
function NoticeQueue.stepAside(queue: Queue): boolean
	local showing = queue.showing
	if showing == nil then
		return false
	end
	local at = 1
	while queue.waiting[at] and NoticeQueue.urgent(queue.waiting[at]) do
		at += 1
	end
	table.insert(queue.waiting, at, showing)
	queue.showing = nil
	return true
end

-- The one showing is done, at `now` in seconds. Leave that out for one that went because it no longer held.
function NoticeQueue.finish(queue: Queue, now: number?)
	local showing = queue.showing
	if showing and NoticeQueue.urgent(showing) then
		queue.warned = if now then { text = showing.text, count = showing.count, at = now } else nil
	end
	queue.showing = nil
end

-- Whether the one showing is a warning that has been said more than once.
function NoticeQueue.isRepeat(queue: Queue): boolean
	local showing = queue.showing
	return showing ~= nil and showing.count > 1 and NoticeQueue.urgent(showing)
end

-- How long the one showing stays. `others` is how many more wait elsewhere for the same place on the screen, such as
-- the cards for finds and rewards.
function NoticeQueue.seconds(queue: Queue, others: number?): number
	if NoticeQueue.isRepeat(queue) then
		return NoticeQueue.REPEAT_SECONDS
	end
	dropStale(queue)
	local waiting = #queue.waiting + (others or 0)
	local needs = if queue.showing then queue.showing.seconds or 0 else 0
	if waiting > NoticeQueue.MOST_WAITING then
		return math.max(needs, NoticeQueue.QUICK_SECONDS)
	end
	return math.max(needs, if waiting > 0 then NoticeQueue.BUSY_SECONDS else NoticeQueue.SECONDS)
end

function NoticeQueue.clear(queue: Queue)
	queue.showing = nil
	table.clear(queue.waiting)
end

return NoticeQueue
