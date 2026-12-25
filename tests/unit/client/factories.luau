--!strict
-- Real factories for every layer: what the balance player builds, step by step (tools/balance/plans.luau), put up at
-- once.

local place = require("../../place")

local Content = place.load("src/shared/content/Content")
local Plans = require("../../../tools/balance/plans")
local Sim = place.load("src/shared/sim/Sim")

local factories = {}

export type Factory = { world: any, steps: { string }, knows: (recipeId: string) -> boolean }

-- All the steps, from layer 1 down, in the order they are built.
local steps: { any } = {}
local byId: { [string]: any } = {}
for _, plan in Plans :: { { any } } do
	for _, step in plan do
		table.insert(steps, step)
		byId[step.id] = step
	end
end

-- Whether something that comes after a quest has come by the time of another.
local function isAfter(after: { number }?, layer: number, quest: number): boolean
	return after == nil or after[1] < layer or (after[1] == layer and after[2] < quest)
end

-- The recipes that quests before one unlock.
local function recipesBy(layer: number, quest: number): { [string]: boolean }
	local known: { [string]: boolean } = {}
	for on = 1, layer do
		for index, def in Content.quests[on] do
			if on < layer or index < quest then
				for _, unlock in def.unlocks do
					if unlock.kind == "recipe" then
						known[unlock.id] = true
					end
				end
			end
		end
	end
	return known
end

local function commandsOf(world: any, op: any): { any }
	local list: { any } = {}
	if op.kind == "place" then
		table.insert(list, {
			kind = "Place",
			typeId = op.typeId,
			floor = op.floor,
			x = op.x,
			z = op.z,
			rot = op.rot,
			config = op.config,
			filter = op.filter,
			tier = 1,
		})
	elseif op.kind == "belt" then
		for _, cell in op.cells do
			table.insert(
				list,
				{ kind = "Place", typeId = "belt", floor = op.floor, x = cell.x, z = cell.z, rot = cell.rot, tier = 1 }
			)
		end
	else
		local seen: { [number]: boolean } = {}
		for z = op.z0 or op.z, op.z1 or op.z do
			for x = op.x0 or op.x, op.x1 or op.x do
				local there = world:buildingAt(1, op.floor, x, z)
				if there and there.id > 0 and not seen[there.id] then
					seen[there.id] = true
					table.insert(
						list,
						if op.kind == "clear"
							then { kind = "Remove", id = there.id }
							else { kind = "SetTier", id = there.id, tier = op.tier }
					)
				end
			end
		end
	end
	return list
end

-- What has been built by a quest: everything the player could have, or, with `only`, those steps and what they need.
function factories.by(layer: number, quest: number, only: { string }?): Factory
	local wanted: { [string]: boolean }? = nil
	if only then
		local list: { [string]: boolean } = {}
		local function add(id: string)
			if not list[id] then
				list[id] = true
				for _, need in byId[id].needs or {} do
					add(need)
				end
			end
		end
		for _, id in only do
			add(id)
		end
		wanted = list
	end
	local known = recipesBy(layer, quest)
	local world = Sim.new(Content)
	world:addPlot(1, 0)
	if layer > 1 then
		world:apply(1, { kind = "UnlockFloor", floor = layer })
	end
	for id in known do
		world:apply(1, { kind = "UnlockRecipe", recipeId = id })
	end
	world:step()
	local done: { [string]: boolean } = {}
	local built: { string } = {}
	local again = true
	while again do
		again = false
		for _, step in steps do
			local isReady = not done[step.id]
				and tonumber(string.sub(step.id, 1, 1)) :: number <= layer
				and (wanted == nil or wanted[step.id])
				and isAfter(step.after, layer, quest)
			for _, need in step.needs or {} do
				isReady = isReady and done[need] == true
			end
			if isReady then
				for _, op in step.ops do
					for _, command in commandsOf(world, op) do
						world:apply(1, command)
					end
					world:step()
				end
				done[step.id], again = true, true
				table.insert(built, step.id)
			end
		end
	end
	world:drainStats(1)
	return {
		world = world,
		steps = built,
		knows = function(id)
			return known[id] == true
		end,
	}
end

-- The steps that could have been taken by a quest, the ones of its own layer first.
function factories.steps(layer: number, quest: number): { string }
	local list: { string } = {}
	for on = layer, 1, -1 do
		for _, step in Plans[on] :: { any } do
			if isAfter(step.after, layer, quest) and not string.find(step.id, "-mk", 1, true) then
				table.insert(list, step.id)
			end
		end
	end
	return list
end

return factories
