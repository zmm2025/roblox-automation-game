--!strict
-- When to say that a line on the player's floor is stuck: once a break in it has lasted a few seconds, and not while
-- the player is still building that very line; and when its chip shows. Pure, so the tests run it under Lune.

export type Break = {
	-- Where the line stops, in cells, and since when on os.clock().
	floor: number,
	x: number,
	z: number,
	since: number,
}

export type Cell = { floor: number, x: number, z: number }

export type Edit = {
	-- When the player last changed their factory, and the cells that it touched.
	at: number,
	cells: { Cell },
}

local Stuck = {}

-- How long a break has to last to be called stuck.
Stuck.SECONDS = 4
-- How long after a change near it a break is left alone while the player is building.
Stuck.QUIET_SECONDS = 10
-- How near, in cells, a change has to be to a break to be part of the same line.
Stuck.NEAR_CELLS = 6

local function isNear(edit: Edit, broken: Break): boolean
	for _, cell in edit.cells do
		local apart = math.max(math.abs(cell.x - broken.x), math.abs(cell.z - broken.z))
		if cell.floor == broken.floor and apart <= Stuck.NEAR_CELLS then
			return true
		end
	end
	return false
end

-- The break to tell the player about, the one that has lasted longest, or nil. `told` is the cell on a line that the guide
-- tells the player about already, if it does.
function Stuck.pick(breaks: { Break }, now: number, edit: Edit, isBuilding: boolean, told: Cell?): Break?
	local best: Break? = nil
	for _, broken in breaks do
		local isLong = now - broken.since >= Stuck.SECONDS
		local isBusy = isBuilding and now - edit.at < Stuck.QUIET_SECONDS and isNear(edit, broken)
		local isTold = told ~= nil and isNear({ at = now, cells = { told } }, broken)
		if isLong and not isBusy and not isTold and (best == nil or broken.since < best.since) then
			best = broken
		end
	end
	return best
end

export type Chip = {
	-- A stuck line has been picked to tell the player about.
	stuck: boolean,
	-- The player has had a line reach the Core at least once. Until then the tutorial says what to do.
	joined: boolean,
	-- Build mode is open: the break's own marker and the pointer at the edge of the screen say it there.
	building: boolean,
	-- Something bigger has the screen: a cinematic, a rare find, an open screen or a rare find's Look button.
	busy: boolean,
}

-- Whether the chip that says a line is stuck shows.
function Stuck.chipShown(chip: Chip): boolean
	return chip.stuck and chip.joined and not chip.building and not chip.busy
end

-- Keeps when each break was first seen: `seen` is by key, from one look to the next. Returns the breaks with `since`.
function Stuck.track(
	seen: { [string]: number },
	found: { { floor: number, x: number, z: number } },
	now: number
): { Break }
	local still: { [string]: boolean } = {}
	local list: { Break } = {}
	for _, cell in found do
		local key = `{cell.floor} {cell.x} {cell.z}`
		if not still[key] then
			still[key] = true
			seen[key] = seen[key] or now
			table.insert(list, { floor = cell.floor, x = cell.x, z = cell.z, since = seen[key] })
		end
	end
	for key in seen do
		if not still[key] then
			seen[key] = nil
		end
	end
	return list
end

return Stuck
