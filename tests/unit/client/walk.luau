--!strict
-- A player who does exactly what the guide says on layer 1, in the real simulation: each part where the arrow puts it,
-- each Belt along the cells it marks, and nothing it doesn't ask for.

local kit = require("../build/kit")
local place = require("../../place")

local Content = place.load("src/shared/content/Content")
local Flow = place.load("src/client/guide/Flow")
local Orient = place.load("src/client/build/Orient")
local Preview = place.load("src/client/build/Preview")
local Sim = place.load("src/shared/sim/Sim")
local Spot = place.load("src/client/build/Spot")
local Steps = place.load("src/client/guide/Steps")

local walk = {}

local FLOOR = 1
local FORGE_QUEST = 3
-- Long enough for the first items along any line on the floor.
local RUN_TICKS = 900
local LOOK_TICKS = 50

walk.ROCKS = Content.floors[FLOOR].nodes

-- An empty plot, with the real rocks.
function walk.world(): any
	local world = Sim.new(Content)
	world:addPlot(1, 0)
	world:step()
	return world
end

function walk.preview(world: any): any
	return Preview.new(world, 1)
end

-- The number of a kind of building there are, at a Level or higher.
local function count(preview: any, typeId: string, tier: number?): number
	local found = 0
	preview:each(function(building)
		if building.typeId == typeId and building.tier >= (tier or 1) then
			found += 1
		end
	end)
	return found
end

local function lowest(preview: any, typeId: string, tier: number): any
	local found: any = nil
	preview:each(function(building)
		if building.typeId == typeId and building.tier < tier and (found == nil or building.id < found.id) then
			found = building
		end
	end)
	return found
end

export type Asked = { step: any, survey: any, spot: any }

-- What the guide says for some steps and a goal with this built. `changes` go on top of how things stand: cash for
-- anything, standing at home, with nothing in hand.
function walk.ask(preview: any, steps: { string }?, goal: any, changes: { [string]: any }?): Asked
	local survey = Flow.survey(preview, FLOOR)
	local facts = Flow.facts(preview, FLOOR, survey)
	local wanted = Flow.forgeWanted(facts, goal)
	local spot = if wanted then Flow.forgeSpot(preview, FLOOR, nil, wanted == "whole") else nil
	local lower = 0
	if goal.kind == "have" then
		lower = count(preview, goal.id) - count(preview, goal.id, goal.tier)
	end
	local state: any = {
		goal = goal,
		left = goal.count,
		progress = 0,
		bag = 0,
		bagSize = 10,
		cash = 1_000_000,
		drillPrice = if #Flow.freeNodes(preview, FLOOR) > 0 then 10 else nil,
		forgePrice = 40,
		upgradePrice = 100,
		forgeSpot = if spot == nil then nil elseif spot.onBelt then "belt" else "drill",
		isHome = true,
		standing = FLOOR,
		partFloor = FLOOR,
		isBuilding = false,
		lower = lower,
		crafters = 0,
		lifts = 0,
		generators = 0,
	}
	for key, value in facts do
		state[key] = value
	end
	local more: { [string]: any } = changes or {}
	for key, value in more do
		state[key] = value
	end
	local _, step = Steps.current(steps, state)
	return { step = step, survey = survey, spot = spot }
end

-- Puts a part down the way build mode turns it, on top of any Belts there.
function walk.put(world: any, typeId: string, x: number, z: number)
	local preview = walk.preview(world)
	local rot = Orient.best(preview, typeId, FLOOR, x, z, kit.S)
	local ok, reason, replaced = Spot.check(preview, typeId, FLOOR, x, z, rot)
	if not ok then
		error(`a {typeId} doesn't go at {x},{z}: {reason}`)
	end
	local commands: { any } = {}
	for _, belt in replaced do
		table.insert(commands, { kind = "Remove", id = belt.id })
	end
	table.insert(commands, { kind = "Place", typeId = typeId, floor = FLOOR, x = x, z = z, rot = rot, tier = 1 })
	kit.apply(world, commands)
end

-- Lays Belts along a marked way. Its last cell is what they join.
function walk.lay(world: any, path: { any })
	local commands: { any } = {}
	for index = 1, #path - 1 do
		local from, to = path[index], path[index + 1]
		local rot = if to.x > from.x then kit.E elseif to.x < from.x then kit.W elseif to.z > from.z then kit.S else kit.N
		table.insert(
			commands,
			{ kind = "Place", typeId = "belt", floor = FLOOR, x = from.x, z = from.z, rot = rot, tier = 1 }
		)
	end
	kit.apply(world, commands)
end

-- Does what a step says. `rock` is the free rock that the arrow for a Drill is on, which is whichever is nearest.
local function act(world: any, preview: any, asked: Asked, goal: any, rock: (free: { any }) -> any)
	local step = asked.step
	local id = step.id
	if id == "place_drill" then
		local at = rock(Flow.freeNodes(preview, FLOOR))
		walk.put(world, "drill", at.x, at.z)
		return
	elseif id == "upgrade_part" then
		local building = lowest(preview, goal.id, goal.tier)
		kit.apply(world, { { kind = "SetTier", id = building.id, tier = building.tier + 1 } })
		return
	elseif step.target == "forgeSpot" then
		walk.put(world, "forge", asked.spot.x, asked.spot.z)
		return
	end
	local mark = Flow.mark(preview, FLOOR, asked.survey, step.target)
	if mark and mark.path then
		walk.lay(world, mark.path)
	elseif mark and id == "resume_part" then
		kit.apply(world, { { kind = "Pause", id = mark.building.id, paused = false } })
	elseif mark and id == "clash_part" then
		kit.apply(world, { { kind = "Remove", id = mark.building.id } })
	else
		error(`{id} marks nothing to build`)
	end
end

-- Does what the guide says for some steps, until they are done.
function walk.obey(world: any, steps: { string }, goal: any, rock: (free: { any }) -> any)
	for _ = 1, 10 do
		local preview = walk.preview(world)
		local asked = walk.ask(preview, steps, goal)
		if asked.step == nil then
			return
		end
		act(world, preview, asked, goal, rock)
	end
	error("the guide goes on and on")
end

-- Whether an item gets sold, once what is built now has had time to run.
function walk.sells(world: any, item: string): boolean
	world:drainStats(1)
	for tick = 1, RUN_TICKS do
		world:stepPlot(1)
		if tick % LOOK_TICKS == 0 and world:drainStats(1).soldCount[item] then
			return true
		end
	end
	return false
end

-- Follows the guide from one of layer 1's quests on, claiming each as it is met, until Sun Bars sell for one that asks
-- for them. Returns the steps that it took, by id. Fails when a step can't be done, when nothing sells though the guide
-- has nothing more to say, and after `limit` steps.
function walk.follow(world: any, quest: number, limit: number, rock: (free: { any }) -> any): { string }
	local done: { string } = {}
	local function fail(why: string): never
		error(`{why}, on quest {quest}, after {table.concat(done, ", ")}`, 0)
	end
	while true do
		local def = Content.quests[FLOOR][quest]
		local goal = def.goal
		local preview = walk.preview(world)
		if goal.kind == "have" and count(preview, goal.id, goal.tier) >= goal.count then
			quest += 1
			continue
		end
		local asked = walk.ask(preview, def.steps, goal)
		local step = asked.step
		if step == nil or step.id == "watch" then
			if goal.kind == "have" then
				-- The quest itself says what to do: 4 Drills.
				local at = rock(Flow.freeNodes(preview, FLOOR))
				walk.put(world, goal.id, at.x, at.z)
				continue
			elseif not walk.sells(world, goal.item) then
				fail(`{if step then step.id else "nothing"} is all it says and no {goal.item} sells`)
			elseif quest >= FORGE_QUEST then
				return done
			end
			quest += 1
			continue
		end
		if #done >= limit then
			fail(`still {step.id}`)
		end
		table.insert(done, step.id)
		local ok, problem = pcall(function(): any
			act(world, preview, asked, goal, rock)
			return nil
		end)
		if not ok then
			fail(tostring(problem))
		end
	end
end

return walk
