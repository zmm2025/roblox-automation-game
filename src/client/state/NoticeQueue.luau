--!strict
-- Paces the toasts: one at a time, the rest waiting their turn. Saying the same thing again counts up on the one that
-- says it instead of adding another. When too many are waiting, the ones worth least are dropped, so a busy minute
-- never becomes a minute of pop-ups. A warning answers something the player just did, so it goes next and cuts the
-- one showing short. Pure, so the tests run it under Lune.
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
}

export type Queue = {
	showing: Notice?,
	waiting: { Notice },
	lastId: number,
}

-- What became of something added: it counted up on the one showing, or on one waiting; it waits; or it was dropped.
export type Added = "bumped" | "merged" | "queued" | "dropped"

local NoticeQueue = {}

-- The most that wait behind the one showing.
NoticeQueue.MOST_WAITING = 3
-- How long one shows, in seconds: by itself, and when others are waiting behind it.
NoticeQueue.SECONDS = 2.8
NoticeQueue.BUSY_SECONDS = 1.7
-- Between two.
NoticeQueue.GAP_SECONDS = 0.25
-- How long the one showing has left once a warning arrives.
NoticeQueue.CUT_SECONDS = 0.3

-- What each is worth, when there are too many: the lowest are dropped first.
local WORTH: { [string]: number } = { warning = 4, rare = 2, success = 2, info = 1 }
-- The lowest variant turns up every minute or two; the others are events.
local VARIANT_WORTH: { [string]: number } = { shiny = 1 }
local RARE_VARIANT = 5

function NoticeQueue.new(): Queue
	return { showing = nil, waiting = {}, lastId = 0 }
end

function NoticeQueue.worth(notice: { tone: string, variant: string? }): number
	if notice.variant then
		return VARIANT_WORTH[notice.variant] or RARE_VARIANT
	end
	return WORTH[notice.tone] or 1
end

-- Whether it answers something the player just did.
function NoticeQueue.urgent(notice: { tone: string }): boolean
	return notice.tone == "warning"
end

-- Adds something to say. Also returns whether the one showing should be cut short for it.
function NoticeQueue.add(
	queue: Queue,
	said: { text: string, tone: string, icon: string?, variant: string? }
): (Added, boolean)
	local showing = queue.showing
	if showing and showing.text == said.text then
		showing.count += 1
		return "bumped", false
	end
	for _, waiting in queue.waiting do
		if waiting.text == said.text then
			waiting.count += 1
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
	}
	local urgent = NoticeQueue.urgent(notice)
	if urgent then
		-- Ahead of everything but other warnings.
		local at = 1
		while queue.waiting[at] and NoticeQueue.urgent(queue.waiting[at]) do
			at += 1
		end
		table.insert(queue.waiting, at, notice)
	else
		table.insert(queue.waiting, notice)
	end
	local dropped = false
	while #queue.waiting > NoticeQueue.MOST_WAITING do
		-- The one worth least goes, and of those the one that has waited longest: it's the stalest.
		local worst = 1
		for index = 2, #queue.waiting do
			if NoticeQueue.worth(queue.waiting[index]) < NoticeQueue.worth(queue.waiting[worst]) then
				worst = index
			end
		end
		if queue.waiting[worst] == notice then
			dropped = true
		end
		table.remove(queue.waiting, worst)
	end
	if dropped then
		return "dropped", false
	end
	return "queued", urgent and showing ~= nil and not NoticeQueue.urgent(showing)
end

-- The next one to show, which becomes the one showing. Call it when nothing is.
function NoticeQueue.next(queue: Queue): Notice?
	queue.showing = table.remove(queue.waiting, 1)
	return queue.showing
end

-- The one showing is done.
function NoticeQueue.finish(queue: Queue)
	queue.showing = nil
end

-- How long the one showing stays.
function NoticeQueue.seconds(queue: Queue): number
	return if #queue.waiting > 0 then NoticeQueue.BUSY_SECONDS else NoticeQueue.SECONDS
end

-- Takes back something waiting to be said, such as "Bag full" once the bag is sold. Returns whether the one showing
-- says it, for the caller to take down.
function NoticeQueue.unsay(queue: Queue, text: string): boolean
	for index = #queue.waiting, 1, -1 do
		if queue.waiting[index].text == text then
			table.remove(queue.waiting, index)
		end
	end
	return queue.showing ~= nil and (queue.showing :: Notice).text == text
end

function NoticeQueue.clear(queue: Queue)
	queue.showing = nil
	table.clear(queue.waiting)
end

return NoticeQueue
