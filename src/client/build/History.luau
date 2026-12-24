--!strict
-- What the player has built lately, so that they can undo it. Buildings get new ids when they're put back, so this
-- remembers them by where they are.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Preview = require(script.Parent.Preview)
local Types = require(ReplicatedStorage.Shared.sim.Types)

type Done = {
	kind: "Place" | "Remove" | "Move" | "SetTier",
	-- As it was before (nil for one that was placed), and as it was after (nil for one that was removed).
	before: Preview.Building?,
	after: Preview.Building?,
}

-- Several things that were done together.
export type Step = { Done }

local History = {}
History.__index = History

export type History = typeof(setmetatable({} :: { steps: { Step }, most: number }, History))

-- Remembers up to `most` steps.
function History.new(most: number): History
	return setmetatable({ steps = {}, most = most }, History)
end

local function copy(building: Preview.Building): Preview.Building
	return {
		id = building.id,
		typeId = building.typeId,
		floor = building.floor,
		x = building.x,
		z = building.z,
		rot = building.rot,
		tier = building.tier,
		config = building.config,
		paused = building.paused,
	}
end

-- Runs commands on a preview, and returns what they did.
function History.run(preview: Preview.Preview, commands: { Types.Command }): Step
	local step: Step = {}
	for _, command in commands do
		local before: Preview.Building? = nil
		if command.kind == "Remove" or command.kind == "Move" or command.kind == "SetTier" then
			local found = preview:building(command.id)
			before = if found then copy(found) else nil
		end
		local after = preview:run(command)
		if command.kind == "Place" or (before and command.kind ~= "Configure") then
			table.insert(step, {
				kind = command.kind :: any,
				before = before,
				after = if after then copy(after) else nil,
			})
		end
	end
	return step
end

function History.push(self: History, step: Step)
	table.insert(self.steps, step)
	if #self.steps > self.most then
		table.remove(self.steps, 1)
	end
end

-- Forgets every step.
function History.clear(self: History)
	table.clear(self.steps)
end

-- Takes off the last step.
function History.pop(self: History): Step?
	return table.remove(self.steps)
end

function History.count(self: History): number
	return #self.steps
end

local function place(building: Preview.Building, paused: boolean?): Types.Command
	return {
		kind = "Place",
		typeId = building.typeId,
		floor = building.floor,
		x = building.x,
		z = building.z,
		rot = building.rot,
		tier = building.tier,
		config = building.config,
		paused = paused,
	}
end

-- The commands that undo a step, leaving out anything that has changed since, and anything that now has something else
-- in its place. Runs them on the preview.
function History.undo(step: Step, preview: Preview.Preview): { Types.Command }
	-- The building that is where one was left, if it's still the same.
	local function find(left: Preview.Building): Preview.Building?
		local found = preview:at(left.floor, left.x, left.z)
		local same = found
			and found.id > 0
			and found.typeId == left.typeId
			and found.x == left.x
			and found.z == left.z
			and found.floor == left.floor
		return if same then found else nil
	end

	local commands: { Types.Command } = {}
	local function add(command: Types.Command)
		table.insert(commands, command)
		preview:run(command)
	end
	local function fits(building: Preview.Building, ignoreId: number?): boolean
		return (
			Placement.canPlace(
				preview.placement,
				building.typeId,
				building.floor,
				building.x,
				building.z,
				building.rot,
				building.config,
				ignoreId
			)
		)
	end
	for i = #step, 1, -1 do
		local done = step[i]
		local before, after = done.before, done.after
		local found = if after then find(after) else nil
		if done.kind == "Remove" and before then
			if fits(before) then
				add(place(before, before.paused))
			end
		elseif found then
			if done.kind == "Place" then
				add({ kind = "Remove", id = found.id })
			elseif done.kind == "Move" and before then
				if fits(before, found.id) then
					add({
						kind = "Move",
						id = found.id,
						floor = before.floor,
						x = before.x,
						z = before.z,
						rot = before.rot,
					})
				end
			elseif done.kind == "SetTier" and before and after and found.tier == after.tier then
				-- Nothing can be downgraded, so a new one takes its place, paused if this one is now.
				add({ kind = "Remove", id = found.id })
				add(place(before, found.paused))
			end
		end
	end
	return commands
end

return History
