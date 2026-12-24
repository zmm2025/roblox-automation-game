--!strict
-- The cards for new Codex discoveries, one at a time. One that is cut short comes back once: see NoticeTurn. No Roblox APIs, so the tests run it under Lune.
--
--   local queue = Discoveries.new()
--   Discoveries.push(queue, "sunstone_bar", "none")
--   local card = Discoveries.next(queue, isBlocked)   -- the card to show now, if any
--   Discoveries.finish(queue)                         -- once it has gone
--   Discoveries.putBack(queue)                        -- or, when something bigger cut it short

local NoticeTurn = require("../state/NoticeTurn")

export type Card = {
	item: string,
	variant: string,
	-- How many more discoveries were left out after this one, when a lot came at once.
	more: number,
	-- How long it has left, once it has been up.
	time: NoticeTurn.Time?,
}

export type Queue = {
	waiting: { Card },
	showing: Card?,
	-- Left out, and not yet said.
	extra: number,
}

local Discoveries = {}

-- The most cards waiting. Any more are counted on the last one instead.
Discoveries.MOST = 6
-- How long a card stays up, alone and with others waiting.
Discoveries.SECONDS = 2.6
Discoveries.QUICK_SECONDS = 1.5

function Discoveries.new(): Queue
	return { waiting = {}, showing = nil, extra = 0 }
end

local function isQueued(queue: Queue, item: string, variant: string): boolean
	local showing = queue.showing
	if showing and showing.item == item and showing.variant == variant then
		return true
	end
	for _, card in queue.waiting do
		if card.item == item and card.variant == variant then
			return true
		end
	end
	return false
end

-- Adds a discovery. A rare variant always gets its own card; a plain item is counted instead when too many are waiting.
function Discoveries.push(queue: Queue, item: string, variant: string)
	if isQueued(queue, item, variant) then
		return
	end
	local card: Card = { item = item, variant = variant, more = 0, time = nil }
	if #queue.waiting < Discoveries.MOST then
		table.insert(queue.waiting, card)
		return
	end
	if variant ~= "none" then
		-- Makes room by leaving out the last plain one.
		for index = #queue.waiting, 1, -1 do
			if queue.waiting[index].variant == "none" then
				table.remove(queue.waiting, index)
				table.insert(queue.waiting, card)
				queue.extra += 1
				return
			end
		end
		table.insert(queue.waiting, card)
		return
	end
	queue.extra += 1
end

-- The card to show now: nil while one is showing, while `blocked`, or when there are none.
function Discoveries.next(queue: Queue, blocked: boolean): Card?
	if queue.showing or blocked or #queue.waiting == 0 then
		return nil
	end
	local card = table.remove(queue.waiting, 1) :: Card
	if #queue.waiting == 0 and queue.extra > 0 then
		card.more = queue.extra
		queue.extra = 0
	end
	queue.showing = card
	return card
end

-- The time of the card showing: what it has left, if it has been up before, or `seconds` from now.
function Discoveries.time(queue: Queue, seconds: number): NoticeTurn.Time
	local card = queue.showing
	local time = (card and card.time) or NoticeTurn.time(seconds)
	if card then
		card.time = time
	end
	return time
end

-- How long the card showing should stay up.
function Discoveries.seconds(queue: Queue): number
	return if #queue.waiting > 0 then Discoveries.QUICK_SECONDS else Discoveries.SECONDS
end

-- The card showing has gone.
function Discoveries.finish(queue: Queue)
	queue.showing = nil
end

-- The card showing was cut short by something bigger: it goes back to the front, to be shown again after for the time
-- it has left, unless it has been seen for long enough or came back once already. `forFind` is whether that was a rare
-- find's reveal: see NoticeTurn.stepAside.
function Discoveries.putBack(queue: Queue, forFind: boolean?)
	local card = queue.showing
	if card == nil then
		return
	end
	queue.showing = nil
	local time = card.time
	if time and (if forFind then NoticeTurn.stepAside(time) else NoticeTurn.interrupt(time)) then
		return
	end
	queue.extra += card.more
	table.insert(queue.waiting, 1, { item = card.item, variant = card.variant, more = 0, time = card.time })
end

-- Forgets everything waiting, such as when the player opens the Codex to see it all.
function Discoveries.clear(queue: Queue)
	table.clear(queue.waiting)
	queue.extra = 0
end

return Discoveries
