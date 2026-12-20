--!strict
-- Works out the belts that a drag lays.
--
-- The line goes from where the drag started to where it is now, with one bend at most. It joins onto whatever is at
-- either end, crosses other belts with bridges, and turns belts it goes along to face the same way.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Layout = require(script.Parent.Parent.factory.Layout)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Ports = require(script.Parent.Ports)
local Preview = require(script.Parent.Preview)
local Types = require(ReplicatedStorage.Shared.sim.Types)

local Reason = Placement.Reason

export type Cell = { x: number, z: number }

export type Drag = {
	floor: number,
	from: Cell,
	to: Cell,
	-- The way a single belt faces.
	rot: number,
	-- Whether to set off east or west before north or south, where there's a choice.
	sideways: boolean,
	-- Whether bridges are unlocked.
	bridges: boolean,
	-- The Mk to lay.
	tier: number,
}

export type Step = {
	x: number,
	z: number,
	-- The way items leave.
	rot: number,
	-- What happens here. `turn` makes a belt that is already here face another way, and `keep` leaves it alone.
	action: "belt" | "bridge" | "turn" | "keep",
	-- What is here now.
	existing: Preview.Building?,
	-- "Ok", or why it can't be done.
	reason: string,
}

export type Plan = {
	-- In the order that items go along.
	steps: { Step },
	-- "Ok", or the first reason that it can't be done.
	reason: string,
	-- Steps that change something.
	changes: number,
	-- Whether its items go into something that sells them.
	sells: boolean?,
}

local BeltPlan = {}

-- On top of Placement's reasons.
BeltPlan.BRIDGE_LOCKED = "BridgeLocked"
BeltPlan.OUTPUT_SIDE = "OutputSide"

local N, E, S, W = 0, 1, 2, 3

local function direction(from: Cell, to: Cell): number
	if to.x ~= from.x then
		return if to.x > from.x then E else W
	end
	return if to.z > from.z then S else N
end

-- The cells from one to another, with one bend at most.
local function trace(from: Cell, to: Cell, sideways: boolean): { Cell }
	local cells = { { x = from.x, z = from.z } }
	local x, z = from.x, from.z
	local function run(isSideways: boolean)
		while if isSideways then x ~= to.x else z ~= to.z do
			if isSideways then
				x += math.sign(to.x - x)
			else
				z += math.sign(to.z - z)
			end
			table.insert(cells, { x = x, z = z })
		end
	end
	run(sideways)
	run(not sideways)
	return cells
end

-- Whether a belt can be crossed by a line going in a direction: it has to go straight on itself, and nothing may come
-- in from the sides. `fromLine` is when what comes in from behind is the line itself: a belt the player is carrying on
-- from, which ends against the side of the one in the way. Its items go over on the bridge instead of joining.
local function canCross(preview: Preview.Preview, floor: number, cell: Cell, dir: number, fromLine: boolean): boolean
	local view = preview.layout
	return not Ports.fedFrom(view, floor, cell.x, cell.z, dir)
		and (fromLine or not Ports.fedFrom(view, floor, cell.x, cell.z, Grid.opposite(dir)))
end

-- Whether a bridge carries items straight on in a direction.
local function bridges(preview: Preview.Preview, floor: number, bridge: Preview.Building, dir: number): boolean
	if dir == bridge.rot or dir == Layout.crossing(preview.layout, bridge) then
		return true
	end
	-- Its second lane turns round for whatever feeds it, unless something already does from the other end.
	return dir ~= Grid.opposite(bridge.rot) and not Ports.fedFrom(preview.layout, floor, bridge.x, bridge.z, dir)
end

-- What to do on a cell that something is already on. `came` is the way items come into it, and `leave` the way they go
-- out: nil at the line's first and last cells.
local function reuse(
	preview: Preview.Preview,
	drag: Drag,
	cell: Cell,
	existing: Preview.Building,
	came: number?,
	leave: number?,
	fromLine: boolean
): ("bridge" | "turn" | "keep", string)
	local kind = Ports.kindOf(preview.layout, existing)
	local rot = existing.rot
	if kind == "belt" then
		if leave == nil then
			return "keep", if came == Grid.opposite(rot) then Reason.Occupied else Reason.Ok
		elseif leave == rot then
			return "keep", Reason.Ok
		elseif came == leave and leave % 2 ~= rot % 2 then
			if not canCross(preview, drag.floor, cell, leave, fromLine) then
				return "bridge", Reason.Occupied
			end
			return "bridge", if drag.bridges then Reason.Ok else BeltPlan.BRIDGE_LOCKED
		elseif came == nil and leave == Grid.opposite(rot) then
			-- Back the way its items come from.
			return "turn", if canCross(preview, drag.floor, cell, rot, false) then Reason.Ok else Reason.Occupied
		end
		return "turn", Reason.Ok
	end
	local dir = leave or came
	local ok = false
	if dir == nil then
		ok = true
	elseif kind == "bridge" then
		ok = (came == nil or leave == nil or came == leave) and bridges(preview, drag.floor, existing, dir)
	elseif kind == "splitter" or kind == "sorter" then
		ok = (came == nil or came == rot) and (leave == nil or leave ~= Grid.opposite(rot))
	elseif kind == "lift" then
		if existing.floor == drag.floor then
			ok = leave == nil and came == rot
		else
			ok = came == nil and leave == rot
		end
	end
	return "keep", if ok then Reason.Ok else Reason.Occupied
end

-- Plans one way of going from a cell to another. `source` is the machine that the line comes out of.
local function lay(
	preview: Preview.Preview,
	drag: Drag,
	from: Cell,
	to: Cell,
	sideways: boolean,
	source: Preview.Building?
): Plan
	local floor, view = drag.floor, preview.layout
	local cells = trace(from, to, sideways)
	local target = preview:at(floor, to.x, to.z)
	local isSolid = target ~= nil and target ~= source and Ports.solid[Ports.kindOf(view, target) :: string] == true
	if not isSolid then
		-- A line that runs into the Core ends at it, joined on, wherever past it the drag went.
		for i = 2, #cells do
			local there = preview:at(floor, cells[i].x, cells[i].z)
			if there and there ~= source and Ports.kindOf(view, there) == "seller" then
				target, isSolid = there, true
				break
			end
		end
	end

	-- Stop at the edge of a machine. `final` is the way into it.
	local final: number? = nil
	if isSolid then
		for i, cell in cells do
			if preview:at(floor, cell.x, cell.z) == target then
				if i > 1 then
					final = direction(cells[i - 1], cell)
				end
				for j = #cells, i, -1 do
					cells[j] = nil
				end
				break
			end
		end
	end

	local plan: Plan = {
		steps = {},
		reason = Reason.Ok,
		changes = 0,
		sells = final ~= nil and target ~= nil and Ports.kindOf(view, target) == "seller",
	}
	local count = #cells
	if count == 0 then
		plan.reason = Reason.Occupied
		return plan
	end
	for i, cell in cells do
		local came = if i > 1 then direction(cells[i - 1], cell) else nil
		local leave = if i < count then direction(cell, cells[i + 1]) else final
		local existing = preview:at(floor, cell.x, cell.z)
		local rot = leave or came or drag.rot
		local step: Step = {
			x = cell.x,
			z = cell.z,
			rot = rot,
			action = "belt",
			existing = existing,
			reason = Reason.Ok,
		}
		if existing then
			if count == 1 and final == nil then
				-- A click on something.
				if Ports.kindOf(view, existing) == "belt" then
					step.action = if existing.rot == rot then "keep" else "turn"
				else
					step.reason = Reason.Occupied
				end
			else
				local before = plan.steps[i - 1]
				local fromLine = before ~= nil and before.rot == came
				step.action, step.reason = reuse(preview, drag, cell, existing, came, leave, fromLine)
			end
			if step.action == "keep" then
				step.rot = existing.rot
			elseif existing.id < 0 then
				-- It isn't there yet, so nothing can be done to it.
				step.reason = Reason.Occupied
			end
		else
			if i == count and final == nil and (came or source) then
				step.rot = Ports.aim(view, floor, cell.x, cell.z, rot, source)
			end
			local _, reason = Placement.canPlace(preview.placement, "belt", floor, cell.x, cell.z, step.rot)
			step.reason = reason
		end
		if i == count and final then
			if not Ports.accepts(view, floor, cell.x + Grid.DX[final + 1], cell.z + Grid.DZ[final + 1], final) then
				step.reason = if target and Ports.kindOf(view, target) ~= "drill"
					then BeltPlan.OUTPUT_SIDE
					else Reason.Occupied
			end
		end
		table.insert(plan.steps, step)
		if step.action ~= "keep" then
			plan.changes += 1
		end
		if plan.reason == Reason.Ok then
			plan.reason = step.reason
		end
	end
	return plan
end

-- Where a line that starts at a cell can come out: the cell itself, or the ones a machine there puts items out on.
local function starts(preview: Preview.Preview, floor: number, cell: Cell): ({ Cell }, Preview.Building?)
	local building = preview:at(floor, cell.x, cell.z)
	local def = building and preview.placement.catalog.byId[building.typeId]
	if building == nil or def == nil then
		return { cell }, nil
	end
	local list = {}
	local function add(x: number, z: number)
		local outX, outZ = Ports.beside(x, z, building.rot)
		if Grid.inBounds(outX, outZ) then
			table.insert(list, { x = outX, z = outZ })
		end
	end
	for _, out in Placement.outputs(def, building.x, building.z, building.rot) do
		add(out.x, out.z)
	end
	if def.kind == "lift" and building.floor ~= floor then
		add(building.x, building.z)
	end
	return if #list > 0 then list else { cell }, if #list > 0 then building else nil
end

-- Whether a drag means items to go from its end to its start: it began at something that sells them, or ended at a
-- drill.
local function isBackwards(preview: Preview.Preview, drag: Drag): boolean
	local first = preview:at(drag.floor, drag.from.x, drag.from.z)
	local last = preview:at(drag.floor, drag.to.x, drag.to.z)
	if first == last then
		return false
	end
	local firstKind = Ports.kindOf(preview.layout, first)
	local lastKind = Ports.kindOf(preview.layout, last)
	if firstKind == "seller" then
		return lastKind ~= "seller"
	end
	return lastKind == "drill" and firstKind ~= "drill"
end

function BeltPlan.drag(preview: Preview.Preview, drag: Drag): Plan
	local from, to, sideways = drag.from, drag.to, drag.sideways
	if isBackwards(preview, drag) then
		from, to = to, from
		sideways = not sideways
	end
	local cells, source = starts(preview, drag.floor, from)
	local rules = drag
	if source then
		-- Straight out of the machine first.
		sideways = source.rot % 2 == 1
		rules = table.clone(drag)
		rules.rot = source.rot
		if preview:at(drag.floor, to.x, to.z) == source then
			local best: Plan? = nil
			for _, cell in cells do
				local plan = lay(preview, rules, cell, cell, sideways, source)
				if best == nil or (best.reason ~= Reason.Ok and plan.reason == Reason.Ok) then
					best = plan
				end
			end
			return best :: Plan
		end
	end

	local best: Plan? = nil
	local bestScore = math.huge
	for _, cell in cells do
		local choices = { sideways }
		if cell.x ~= to.x and cell.z ~= to.z then
			table.insert(choices, not sideways)
		end
		for i, choice in choices do
			local plan = lay(preview, rules, cell, to, choice, source)
			-- Otherwise the shortest, from as near as can be to where the drag began.
			local apart = math.abs(cell.x - from.x) + math.abs(cell.z - from.z)
			local score = #plan.steps * 0.01 + apart * 0.0001 + i
			for _, step in plan.steps do
				if step.reason ~= Reason.Ok then
					score += 1000
				end
			end
			if #plan.steps == 0 then
				score += 10_000
			elseif plan.sells then
				-- Into the Core rather than round it.
				score -= 1.5
			end
			if score < bestScore then
				best, bestScore = plan, score
			end
		end
	end
	return best :: Plan
end

-- The part of a line that can be built: the steps that are no good are left out, and the rest stand. Its reason is "Ok"
-- if that changes anything, or else the line's own reason. A drag that builds anything has worked.
function BeltPlan.trim(plan: Plan): Plan
	local trimmed: Plan = { steps = {}, reason = plan.reason, changes = 0 }
	for _, step in plan.steps do
		if step.reason == Reason.Ok then
			table.insert(trimmed.steps, step)
			if step.action ~= "keep" then
				trimmed.changes += 1
			end
		end
	end
	if trimmed.changes > 0 then
		trimmed.reason = Reason.Ok
	end
	return trimmed
end

-- The commands that lay a line.
function BeltPlan.commands(plan: Plan, floor: number, tier: number): { Types.Command }
	local commands: { Types.Command } = {}
	for _, step in plan.steps do
		local x, z = step.x, step.z
		local existing = step.existing
		if step.action == "belt" then
			table.insert(
				commands,
				{ kind = "Place", typeId = "belt", floor = floor, x = x, z = z, rot = step.rot, tier = tier }
			)
		elseif step.action == "bridge" and existing then
			table.insert(commands, { kind = "Remove", id = existing.id })
			table.insert(commands, {
				kind = "Place",
				typeId = "bridge",
				floor = floor,
				x = x,
				z = z,
				rot = existing.rot,
				tier = existing.tier,
			})
		elseif step.action == "turn" and existing then
			table.insert(commands, { kind = "Move", id = existing.id, floor = floor, x = x, z = z, rot = step.rot })
		end
	end
	return commands
end

return BeltPlan
