--!strict
-- How a building is drawn given what is around it: which way a belt bends, which of a bridge's lanes is the upper one,
-- and the way items go across a cell. No Roblox APIs, so the tests run it under Lune.

local LanePath = require("./LanePath")

-- Indexed by direction + 1. Directions are 0 = north (-z), 1 = east (+x), 2 = south (+z), 3 = west (-x).
local DX = { 0, 1, 0, -1 }
local DZ = { -1, 0, 1, 0 }

export type Building = {
	id: number,
	typeId: string,
	floor: number,
	x: number,
	z: number,
	rot: number,
	tier: number,
	config: number,
}

-- Part of the simulation's LaneRef.
export type Lane = {
	typeId: string,
	slot: number,
	floor: number,
	exitFloor: number,
	x: number,
	z: number,
	dir: number,
	length: number,
}

-- What is on a floor. `at` returns the building on a cell, and `kinds` has the kind of each type.
export type View = {
	at: (floor: number, x: number, z: number) -> any?,
	kinds: { [string]: string },
	-- The way a bridge's crossing lane goes, if it's been worked out.
	crossing: (bridge: any) -> number?,
	-- Where a building takes items in and sends them out (see Openings). Without it, no side counts as fed.
	openings: ((typeId: string, rot: number) -> { Opening })?,
}

-- One side of one cell of a footprint, counted from its north-west corner once it's turned.
export type Opening = { x: number, z: number, dir: number, way: "in" | "out" }

export type Bend = "straight" | "left" | "right"
export type Open = "left" | "right" | "both"

export type Look = {
	-- Belts only.
	bend: Bend,
	-- The rotation to draw the model at.
	turn: number,
	-- Belts next to the upper lane of a bridge slope up to it. The sides items come down from, and whether they go up.
	downFrom: { number },
	up: boolean,
	-- A straight belt fed from the side as well has no rail on that side, so the two read as joined: "left", "right"
	-- or "both", as seen going along the belt. Nil for none.
	open: Open?,
	-- Machines and sellers only: the ways in that something sends items into, by Layout.slot.
	fed: { [string]: boolean }?,
	-- Machines only: the ways out that something takes items from, by Layout.slot. Nil when it isn't known, and then
	-- every way out counts as used.
	sent: { [string]: boolean }?,
	-- The same for two looks that are drawn alike.
	key: string,
}

local Layout = {}

local function beside(view: View, floor: number, x: number, z: number, dir: number): any?
	return view.at(floor, x + DX[dir + 1], z + DZ[dir + 1])
end

-- The other floor of a lift.
function Layout.liftFloor(building: Building): number
	return if building.config % 2 == 1 then building.floor - 1 else building.floor + 1
end

-- The way a bridge's crossing lane goes. The simulation works it out from what is around.
function Layout.crossing(view: View, bridge: Building): number
	return view.crossing(bridge) or (bridge.rot + 1) % 4
end

-- The rotation a bridge's model is drawn at. The model's upper lane runs to the left of its lower one, so whichever of
-- the bridge's lanes goes to the left of the other is the upper one.
function Layout.bridgeTurn(view: View, bridge: Building): number
	local cross = Layout.crossing(view, bridge)
	return if cross == (bridge.rot + 3) % 4 then bridge.rot else cross
end

-- The way a bridge's upper lane goes.
function Layout.upperDir(view: View, bridge: Building): number
	return (Layout.bridgeTurn(view, bridge) + 3) % 4
end

-- Whether what is on a cell sends items out of it in a direction.
function Layout.sends(view: View, building: any?, floor: number, dir: number): boolean
	if building == nil then
		return false
	end
	local kind = view.kinds[building.typeId]
	local rot = building.rot
	if kind == "belt" or kind == "drill" or kind == "machine" or kind == "tube_out" then
		return dir == rot
	elseif kind == "splitter" or kind == "sorter" then
		return dir ~= (rot + 2) % 4
	elseif kind == "lift" then
		return dir == rot and floor == Layout.liftFloor(building)
	elseif kind == "bridge" then
		return dir == rot or dir == Layout.crossing(view, building)
	end
	return false
end

-- Whether items enter a cell from the cell on one side of it.
local function fedFrom(view: View, floor: number, x: number, z: number, side: number): boolean
	return Layout.sends(view, beside(view, floor, x, z, side), floor, (side + 2) % 4)
end

local function isBridgeWithUpper(view: View, building: any?, dir: number): boolean
	return building ~= nil and view.kinds[building.typeId] == "bridge" and Layout.upperDir(view, building) == dir
end

-- Whether items enter a cell from the upper lane of a bridge on one side of it.
local function comesDown(view: View, floor: number, x: number, z: number, side: number): boolean
	return isBridgeWithUpper(view, beside(view, floor, x, z, side), (side + 2) % 4)
end

-- Whether items leave a cell for the upper lane of a bridge.
local function goesUp(view: View, floor: number, x: number, z: number, dir: number): boolean
	return isBridgeWithUpper(view, beside(view, floor, x, z, dir), dir)
end

local function bendOf(view: View, belt: Building): Bend
	local left = (belt.rot + 3) % 4
	local right = (belt.rot + 1) % 4
	if fedFrom(view, belt.floor, belt.x, belt.z, (belt.rot + 2) % 4) then
		return "straight"
	end
	local fromLeft = fedFrom(view, belt.floor, belt.x, belt.z, left)
	local fromRight = fedFrom(view, belt.floor, belt.x, belt.z, right)
	-- Items that come in from the left leave to the left of the way they were going, so the belt bends left.
	return if fromLeft == fromRight then "straight" elseif fromLeft then "left" else "right"
end

-- The name of one side of one cell of a footprint, for Look.fed.
function Layout.slot(opening: Opening): string
	return `{opening.x},{opening.z},{opening.dir}`
end

-- The ways in of a building that something next to it sends items into, and a key that is the same for the same ones.
function Layout.fed(view: View, building: Building): ({ [string]: boolean }?, string)
	local openingsOf = view.openings
	if openingsOf == nil then
		return nil, ""
	end
	local fed: { [string]: boolean } = {}
	local any = false
	local key = ""
	for _, opening in openingsOf(building.typeId, building.rot) do
		if opening.way == "in" then
			local x, z = building.x + opening.x, building.z + opening.z
			if fedFrom(view, building.floor, x, z, opening.dir) then
				local slot = Layout.slot(opening)
				fed[slot] = true
				any = true
				key ..= `f{slot}`
			end
		end
	end
	return if any then fed else nil, key
end

-- Whether what is on a cell takes in items that come from the cell on its side `from`. The same as Links.receiver.
function Layout.takes(view: View, building: any?, floor: number, x: number, z: number, from: number): boolean
	if building == nil then
		return false
	end
	local kind = view.kinds[building.typeId]
	local rot = building.rot
	-- The way the items are going.
	local dir = (from + 2) % 4
	if kind == "belt" then
		return from ~= rot
	elseif kind == "splitter" or kind == "sorter" then
		return dir == rot
	elseif kind == "lift" then
		return dir == rot and floor == building.floor
	elseif kind == "tube_in" then
		return true
	elseif kind == "bridge" then
		return dir == rot or dir == Layout.crossing(view, building)
	elseif kind == "drill" or kind == "tube_out" then
		return false
	end
	local openingsOf = view.openings
	if openingsOf == nil then
		return false
	end
	for _, opening in openingsOf(building.typeId, rot) do
		if
			opening.way == "in"
			and opening.dir == from
			and building.x + opening.x == x
			and building.z + opening.z == z
		then
			return true
		end
	end
	return false
end

-- The ways out of a building that something next to it takes items from, and a key that is the same for the same ones.
-- Nil when the view doesn't know where a building's ways out are.
function Layout.sent(view: View, building: Building): ({ [string]: boolean }?, string)
	local openingsOf = view.openings
	if openingsOf == nil then
		return nil, ""
	end
	local sent: { [string]: boolean } = {}
	local key = ""
	for _, opening in openingsOf(building.typeId, building.rot) do
		if opening.way == "out" then
			local x = building.x + opening.x + DX[opening.dir + 1]
			local z = building.z + opening.z + DZ[opening.dir + 1]
			local other = view.at(building.floor, x, z)
			if Layout.takes(view, other, building.floor, x, z, (opening.dir + 2) % 4) then
				local slot = Layout.slot(opening)
				sent[slot] = true
				key ..= `s{slot}`
			end
		end
	end
	return sent, key
end

function Layout.look(view: View, building: Building): Look
	local kind = view.kinds[building.typeId]
	if kind == "bridge" then
		local turn = Layout.bridgeTurn(view, building)
		return { bend = "straight", turn = turn, downFrom = {}, up = false, open = nil, key = tostring(turn) }
	elseif kind ~= "belt" then
		local fed, key = Layout.fed(view, building)
		local sent, sentKey = Layout.sent(view, building)
		return {
			bend = "straight",
			turn = building.rot,
			downFrom = {},
			up = false,
			open = nil,
			fed = fed,
			sent = sent,
			key = `{building.rot}{key}{sentKey}`,
		}
	end

	local floor, x, z, rot = building.floor, building.x, building.z, building.rot
	local bend: Bend = bendOf(view, building)
	-- The models come in at the back and go out of one side.
	local turn = if bend == "left" then (rot + 1) % 4 elseif bend == "right" then (rot + 3) % 4 else rot
	local downFrom = {}
	local up = goesUp(view, floor, x, z, rot)
	local key = `{bend}{turn}{up}`
	for side = 0, 3 do
		if side ~= rot and comesDown(view, floor, x, z, side) then
			table.insert(downFrom, side)
			key ..= `,{side}`
		end
	end
	local open: Open? = nil
	if bend == "straight" and not up and #downFrom == 0 then
		local fromLeft = fedFrom(view, floor, x, z, (rot + 3) % 4)
		local fromRight = fedFrom(view, floor, x, z, (rot + 1) % 4)
		open = if fromLeft and fromRight then "both" elseif fromLeft then "left" elseif fromRight then "right" else nil
		if open then
			key ..= `o{open}`
		end
	end
	return { bend = bend, turn = turn, downFrom = downFrom, up = up, open = open, key = key }
end

-- Whether the arrows running along a belt run on into the cell ahead, or should stop at the end of this one: they run on
-- into a belt that carries on from this one, straight ahead or turning, but not into the side of a belt that something
-- else feeds from behind, and not into anything else.
function Layout.flowsOn(view: View, belt: Building): boolean
	local ahead = beside(view, belt.floor, belt.x, belt.z, belt.rot)
	if ahead == nil or view.kinds[ahead.typeId] ~= "belt" then
		return false
	end
	return Layout.mainSide(view, ahead) == (belt.rot + 2) % 4
end

-- Whether the arrows on a belt come in from a belt behind it, or should start at its start.
function Layout.flowsIn(view: View, belt: Building): boolean
	local side = Layout.mainSide(view, belt)
	local behind = beside(view, belt.floor, belt.x, belt.z, side)
	return behind ~= nil
		and view.kinds[behind.typeId] == "belt"
		and Layout.sends(view, behind, belt.floor, (side + 2) % 4)
end

-- The side of a cell that a lane's first item comes in from when nothing has yet.
function Layout.mainSide(view: View, belt: Building): number
	local bend = bendOf(view, belt)
	return if bend == "left"
		then (belt.rot + 3) % 4
		elseif bend == "right" then (belt.rot + 1) % 4
		else (belt.rot + 2) % 4
end

-- The way items that came in from `side` go along a lane.
function Layout.route(view: View, lane: Lane, side: number): LanePath.Route
	local kind = view.kinds[lane.typeId]
	local floor, x, z, dir = lane.floor, lane.x, lane.z, lane.dir
	local route: LanePath.Route = {
		kind = "straight",
		side = side,
		dir = dir,
		down = comesDown(view, floor, x, z, side),
		up = goesUp(view, lane.exitFloor, x, z, dir),
		drop = 0,
	}
	if kind == "bridge" then
		local bridge = view.at(floor, x, z)
		if bridge and Layout.upperDir(view, bridge) == dir then
			route.kind = "upper"
		end
	elseif kind == "splitter" or kind == "sorter" then
		route.kind = "splitter"
	elseif kind == "lift" then
		route.kind = "lift"
		route.drop = lane.exitFloor - floor
	elseif kind == "tube_in" then
		route.kind = "tube"
		route.up = false
	elseif kind == "tube_out" then
		route.kind = "catch"
		route.down = false
	elseif side % 2 ~= dir % 2 then
		local belt = view.at(floor, x, z)
		route.kind = if belt and bendOf(view, belt) ~= "straight" then "bend" else "merge"
	end
	return route
end

-- Whether a lane takes items into a machine or a seller.
function Layout.endsInside(view: View, lane: Lane): boolean
	local ahead = beside(view, lane.exitFloor, lane.x, lane.z, lane.dir)
	local kind = ahead and view.kinds[ahead.typeId]
	return kind == "seller" or kind == "generator" or (kind == "machine" and ahead.rot ~= (lane.dir + 2) % 4)
end

-- Whether a lane's items from one side come out of a drill or a machine.
function Layout.startsInside(view: View, lane: Lane, side: number): boolean
	local behind = beside(view, lane.floor, lane.x, lane.z, side)
	local kind = behind and view.kinds[behind.typeId]
	return (kind == "drill" or kind == "machine") and behind.rot == (side + 2) % 4
end

-- Calls `visit` with each cell of a footprint and each one next to it.
function Layout.around(x: number, z: number, width: number, depth: number, visit: (x: number, z: number) -> ())
	for cellX = x - 1, x + width do
		for cellZ = z - 1, z + depth do
			local outsideX = cellX < x or cellX >= x + width
			local outsideZ = cellZ < z or cellZ >= z + depth
			if not (outsideX and outsideZ) then
				visit(cellX, cellZ)
			end
		end
	end
end

return Layout
