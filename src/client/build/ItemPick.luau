--!strict
-- Which item on a belt the inspect card is about, so that the player never has to chase one: pointing anywhere on a
-- belt picks the item nearest the pointer on that cell or the next one either way, and the pick stays on that item,
-- following it along, until the pointer leaves the belts, the item is gone or far from the pointer, or the pointer has
-- been still for a while, when it picks again. Pure, so the tests run it under Lune.
--   local state = ItemPick.new()
--   local uid = ItemPick.step(state, { now = 3, point = { x = 640, y = 300 }, onBelt = true, ... })

export type Point = { x: number, y: number }

export type Facts = {
	now: number,
	-- Where the pointer is on the screen.
	point: Point,
	-- Whether the pointer is on a belt, or anything else that carries items along.
	onBelt: boolean,
	-- How far the picked item is from where the pointer meets the belt, across the floor, in cells: nil once it is gone.
	pickedAway: number?,
	-- The item nearest where the pointer meets the belt, within reach, if there is one.
	nearest: number?,
}

export type State = {
	uid: number?,
	-- When the pointer last moved, and where it was.
	movedAt: number,
	point: Point,
}

local ItemPick = {}

-- How near the pointer an item has to be to be picked: its cell or the next one either way, in cells.
ItemPick.REACH = 1.5
-- How far from the pointer a picked item can get before another is picked, in cells.
ItemPick.KEEP = 3
-- How long the pointer can be still before the nearest item is picked again, in seconds.
ItemPick.STILL_SECONDS = 1.5
-- How far the pointer has to move to count as moving, in pixels.
local MOVED_PIXELS = 2

function ItemPick.new(): State
	return { uid = nil, movedAt = 0, point = { x = 0, y = 0 } }
end

-- The item picked now, if any: see the top.
function ItemPick.step(state: State, facts: Facts): number?
	if math.abs(facts.point.x - state.point.x) + math.abs(facts.point.y - state.point.y) > MOVED_PIXELS then
		state.point = facts.point
		state.movedAt = facts.now
	end
	if not facts.onBelt then
		state.uid = nil
		return nil
	end
	local away = facts.pickedAway
	local keep = state.uid ~= nil
		and away ~= nil
		and away <= ItemPick.KEEP
		and facts.now - state.movedAt < ItemPick.STILL_SECONDS
	if not keep then
		if state.uid ~= nil and facts.nearest ~= state.uid then
			-- Picked again: still for as long again before the next.
			state.movedAt = facts.now
		end
		state.uid = facts.nearest
	end
	return state.uid
end

return ItemPick
