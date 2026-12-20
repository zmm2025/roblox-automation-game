--!strict
-- Why a drill or machine has stopped, in a word the player can act on, and the item it is about. Pure, so the tests
-- run it under Lune. Each machine keeps a Watch, stepped once a tick, so that what it says doesn't flicker:
--   local watch = Stall.watch()
--   Stall.step(watch, { kind = "machine", status = "IdleNoInput", working = false, needs = "sunstone_bar" })
--   -- after Stall.IDLE_TICKS of that: watch.reason == "needsItem", watch.item == "sunstone_bar"

-- "paused" is one the player paused.
export type Reason = "notConnected" | "outputBlocked" | "noInput" | "needsItem" | "wrongItem" | "paused"

export type Facts = {
	-- "drill", "machine", "generator" or anything else.
	kind: string,
	-- What the simulation says it is doing, once that has lasted a moment.
	status: string,
	-- Whether it is working this tick.
	working: boolean,
	-- Whether anything takes what comes out of it. Nil when it isn't known.
	taken: boolean?,
	-- An item it has no use for that is waiting at its input this tick.
	refused: string?,
	-- The item it is short of, when it is idle and that is known.
	needs: string?,
	-- It was put down so recently that its first items may still be on their way: it doesn't say yet that it needs
	-- anything. Whether it is stuck says so at once.
	new: boolean?,
}

export type Watch = {
	-- Ticks since it last worked.
	sinceWork: number,
	-- How much of the time it has been working lately, from 0 to 1.
	busy: number,
	-- Ticks since it last went Stall.GAP_TICKS without working.
	fedFor: number,
	-- The item it has been refusing, for how long, and how long since it last did.
	refused: string?,
	refusedFor: number,
	refusedGone: number,
	-- A different item it is now short of, and for how long.
	nextNeeds: string?,
	nextFor: number,
	-- What it says: why it has stopped, if it has, and the item that is about.
	reason: Reason?,
	item: string?,
	-- How many ticks it has said that.
	held: number,
}

local Stall = {}

-- How long a machine goes without working before it says it needs something, in ticks: 10 a second.
Stall.IDLE_TICKS = 50
-- How long it refuses the same item before it says it can't use it. Long enough for a belt to bring the next one.
Stall.REFUSED_TICKS = 20
-- How long it goes without refusing before that is forgotten. Belts that share a machine take turns at it.
Stall.REFUSED_GONE_TICKS = 10
-- How long it is short of a different item before it says so.
Stall.ITEM_TICKS = 20
-- Once it says it needs something, it keeps saying so while it still goes this long without working now and then.
-- Items trickling in keep it working now and then, and the badge shouldn't blink each time. A Drill feeding a faster
-- machine leaves shorter gaps, so a machine fed steadily stops saying it, however little of the time it works.
Stall.GAP_TICKS = 30
-- How long it goes without such a gap before it stops saying it needs something.
Stall.FED_TICKS = 50
-- How quickly `busy` follows what it is doing: about the last 60 ticks count.
local BUSY_RATE = 1 / 60

function Stall.watch(): Watch
	return {
		sinceWork = 0,
		busy = 0,
		fedFor = 0,
		refused = nil,
		refusedFor = 0,
		refusedGone = 0,
		nextNeeds = nil,
		nextFor = 0,
		reason = nil,
		item = nil,
		held = 0,
	}
end

local function hungry(reason: Reason?): boolean
	return reason == "needsItem" or reason == "noInput"
end

local function decide(watch: Watch, facts: Facts)
	watch.sinceWork = if facts.working then 0 else watch.sinceWork + 1
	watch.busy += ((if facts.working then 1 else 0) - watch.busy) * BUSY_RATE
	watch.fedFor = if watch.sinceWork >= Stall.GAP_TICKS then 0 else watch.fedFor + 1
	if facts.refused then
		if facts.refused == watch.refused then
			watch.refusedFor += 1
		else
			watch.refused = facts.refused
			watch.refusedFor = 1
		end
		watch.refusedGone = 0
	elseif watch.refused then
		watch.refusedGone += 1
		if watch.refusedGone >= Stall.REFUSED_GONE_TICKS then
			watch.refused = nil
			watch.refusedFor = 0
		end
	end

	local kind: string = facts.kind
	if kind ~= "drill" and kind ~= "machine" and kind ~= "generator" then
		watch.reason, watch.item = nil, nil
		return
	end
	local isDrill = kind == "drill"
	if facts.status == "Paused" then
		watch.reason, watch.item = "paused", nil
		return
	end
	if facts.status == "BlockedOutput" and kind ~= "generator" then
		watch.reason = if facts.taken == false then "notConnected" else "outputBlocked"
		watch.item = nil
		return
	end
	if isDrill then
		watch.reason, watch.item = nil, nil
		return
	end
	if watch.refused then
		if watch.refusedFor >= Stall.REFUSED_TICKS then
			watch.reason, watch.item = "wrongItem", watch.refused
		end
		-- Until then it says what it said before.
		return
	end
	if kind == "generator" then
		-- Running out of fuel has its own icon.
		watch.reason, watch.item = nil, nil
		return
	end

	if facts.new then
		-- Too soon to say it needs anything.
		watch.reason, watch.item = nil, nil
		watch.nextNeeds, watch.nextFor = nil, 0
		return
	end

	local starved = watch.sinceWork >= Stall.IDLE_TICKS or (hungry(watch.reason) and watch.fedFor < Stall.FED_TICKS)
	if not starved then
		watch.reason, watch.item = nil, nil
		watch.nextNeeds, watch.nextFor = nil, 0
		return
	end
	local needs = facts.needs
	if needs == nil or needs == watch.item then
		-- Nothing new: a working machine isn't told what it is short of.
		watch.nextNeeds, watch.nextFor = nil, 0
	elseif watch.item == nil or not hungry(watch.reason) then
		watch.item = needs
	elseif needs == watch.nextNeeds then
		watch.nextFor += 1
		if watch.nextFor >= Stall.ITEM_TICKS then
			watch.item = needs
			watch.nextNeeds, watch.nextFor = nil, 0
		end
	else
		watch.nextNeeds, watch.nextFor = needs, 1
	end
	if watch.reason == "wrongItem" and needs == nil then
		watch.item = nil
	end
	watch.reason = if watch.item then "needsItem" else "noInput"
end

function Stall.step(watch: Watch, facts: Facts)
	local reason, item = watch.reason, watch.item
	decide(watch, facts)
	watch.held = if watch.reason == reason and watch.item == item then watch.held + 1 else 0
end

return Stall
