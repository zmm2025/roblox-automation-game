--!strict
-- Keeps the cards for new things from piling up: when several unlock cards are waiting their turn, they become one
-- that says how many ("3 new unlocks"), instead of playing one after another for a minute. Pure, so the tests run it
-- under Lune.

export type Moment = {
	id: number,
	title: string,
	name: string,
	icons: { string },
	note: string?,
	-- "unlock" for what a quest unlocked. Others are never folded together.
	kind: string?,
}

local MomentQueue = {}

-- The most icons one card shows.
MomentQueue.MOST_ICONS = 6

-- The queue with its waiting unlock cards folded into one, where there are at least two. The first card is left alone
-- when it's showing. `many` is the name for several, with "{count}" for how many things they unlock.
function MomentQueue.collapse(queue: { Moment }, isShowing: boolean, many: string): { Moment }
	local first = if isShowing then 2 else 1
	local unlocks: { Moment } = {}
	for index = first, #queue do
		if queue[index].kind == "unlock" then
			table.insert(unlocks, queue[index])
		end
	end
	if #unlocks < 2 then
		return queue
	end
	local icons: { string } = {}
	local notes: { [string]: boolean } = {}
	local note: string? = nil
	local noteCount = 0
	local things = 0
	for _, moment in unlocks do
		things += math.max(#moment.icons, 1)
		for _, icon in moment.icons do
			if #icons < MomentQueue.MOST_ICONS then
				table.insert(icons, icon)
			end
		end
		if moment.note and not notes[moment.note] then
			notes[moment.note] = true
			note = moment.note
			noteCount += 1
		end
	end
	local folded: Moment = {
		id = unlocks[#unlocks].id,
		title = unlocks[1].title,
		name = (string.gsub(many, "{count}", tostring(things))),
		icons = icons,
		-- One note that they all share, or none rather than a pile of them.
		note = if noteCount == 1 then note else nil,
		kind = "unlock",
	}
	local result: { Moment } = {}
	local placed = false
	for index, moment in queue do
		if index >= first and moment.kind == "unlock" then
			if not placed then
				placed = true
				table.insert(result, folded)
			end
		else
			table.insert(result, moment)
		end
	end
	return result
end

return MomentQueue
