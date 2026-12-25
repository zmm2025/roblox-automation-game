--!strict
-- A player who does exactly what the guide says on layer 1, in the real simulation: each part where the arrow puts it,
-- each Belt along the cells it marks, and nothing it doesn't ask for. Along the way it holds each step to what it says: the
-- machine the card names is the one the arrow is on, a Belt from a Drill starts at a Drill, and there is cash for what it
-- asks for.

local kit = require("../build/kit")
local mending = require("./mending")
local place = require("../../place")

local Content = place.load("src/shared/content/Content")
local Flow = place.load("src/client/guide/Flow")
local Orient = place.load("src/client/build/Orient")
local Preview = place.load("src/client/build/Preview")
local Sim = place.load("src/shared/sim/Sim")
local Spot = place.load("src/client/build/Spot")
local Steps = place.load("src/client/guide/Steps")
local Trace = place.load("src/client/guide/Trace")

local walk = {}

local FLOOR = 1
local FORGE_QUEST = 3
-- Long enough for the first items along any line on the floor.
local RUN_TICKS = 900
local LOOK_TICKS = 50
-- And for a line to show that it goes on: what jams it may come just after the first sale.
local GO_ON_TICKS = 150
local PRICES = { drill = 10, forge = 40, upgrade = 100 }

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

-- What a player who follows the guide did: the steps, by id, and how many Belts and Drills they laid. `cash` is what they
-- have; nil for enough for anything.
-- `mended` is how often nothing sold though the quest's own steps were done, and what Mend found got it going.
export type Walked = { steps: { string }, belts: number, drills: number, cash: number?, mended: number }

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
		-- Long enough for a goal of so many to ask for the next one.
		idle = 60,
		drillPrice = if #Flow.freeNodes(preview, FLOOR) > 0 then PRICES.drill else nil,
		forgePrice = PRICES.forge,
		upgradePrice = PRICES.upgrade,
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

-- Whether a cell is one that the ore from a Drill, or what a Forge makes, is sent into: in front of one, or where its Belts
-- end.
local function isAhead(preview: any, typeId: string, cell: any): boolean
	local queue: { any } = {}
	local seen: { [any]: boolean } = {}
	preview:each(function(building)
		if building.typeId == typeId then
			table.insert(queue, building)
		end
	end)
	while #queue > 0 do
		for _, start in Trace.ahead(preview, table.remove(queue)) do
			local there = preview:at(start.floor, start.x, start.z)
			if start.x == cell.x and start.z == cell.z then
				return true
			elseif there and not seen[there] and not Trace.isSolid(preview, there) then
				seen[there] = true
				table.insert(queue, there)
			end
		end
	end
	return false
end

local FROM: { [string]: string } = { draw_belt = "drill", feed_forge = "drill", join_forge = "forge" }
-- What a step to mine for something is for: the steps that may come next.
local SAVES: { [string]: { price: number, next: { [string]: boolean } } } = {
	save_drill = { price = PRICES.drill, next = { place_drill = true } },
	save_forge = { price = PRICES.forge, next = { place_forge = true, place_forge_drill = true } },
	save_upgrade = { price = PRICES.upgrade, next = { upgrade_part = true } },
}

-- Takes what something costs out of a player's cash.
local function pay(walked: Walked, price: number)
	local cash = walked.cash
	if cash then
		if cash < price then
			error(`it asks for what costs {price} with {cash}`)
		end
		walked.cash = cash - price
	end
end

-- Turns a building round until the guide asks for something else.
local function turn(world: any, id: number, isAsked: () -> boolean)
	for _ = 1, 3 do
		local building = walk.preview(world):building(id)
		local move: any = { kind = "Move", id = id, floor = FLOOR, x = building.x, z = building.z }
		move.rot = (building.rot + 1) % 4
		kit.apply(world, { move })
		if not isAsked() then
			return
		end
	end
	error("no way round will do")
end

-- Does what a step says. `rock` is the free rock that the arrow for a Drill is on, which is whichever is nearest.
local function act(
	world: any,
	preview: any,
	asked: Asked,
	goal: any,
	steps: { string }?,
	rock: (free: { any }) -> any,
	walked: Walked
)
	local step = asked.step
	local id = step.id
	local before = SAVES[walked.steps[#walked.steps] or ""]
	table.insert(walked.steps, id)
	if before and not before.next[id] then
		error("it had the player save up for something else")
	end
	local save = SAVES[id]
	if save then
		walked.cash = math.max(walked.cash or 0, save.price)
		return
	elseif id == "place_drill" then
		pay(walked, PRICES.drill)
		local at = rock(Flow.freeNodes(preview, FLOOR))
		walk.put(world, "drill", at.x, at.z)
		walked.drills += 1
		return
	elseif id == "upgrade_part" then
		pay(walked, PRICES.upgrade)
		local building = lowest(preview, goal.id, goal.tier)
		kit.apply(world, { { kind = "SetTier", id = building.id, tier = building.tier + 1 } })
		return
	elseif step.target == "forgeSpot" then
		pay(walked, PRICES.forge)
		walk.put(world, "forge", asked.spot.x, asked.spot.z)
		return
	end
	local mark = Flow.mark(preview, FLOOR, asked.survey, step.target)
	if mark and mark.path then
		if not isAhead(preview, FROM[id], mark.path[1]) then
			error(`the Belt from the {FROM[id]} starts at {mark.path[1].x},{mark.path[1].z}`)
		end
		walked.belts += #mark.path - 1
		walk.lay(world, mark.path)
		return
	end
	local building = mark and mark.building
	if building == nil then
		error("it marks nothing to do")
	elseif building.typeId ~= step.part then
		error(`the card says {step.part} and the arrow is on a {building.typeId}`)
	elseif id == "resume_part" then
		kit.apply(world, { { kind = "Pause", id = building.id, paused = false } })
	elseif id == "clash_part" then
		kit.apply(world, { { kind = "Remove", id = building.id } })
	elseif id == "turn_part" then
		turn(world, building.id, function(): boolean
			local again = walk.ask(walk.preview(world), steps, goal).step
			return again ~= nil and again.id == id
		end)
	else
		error("there is no way for the Belt")
	end
end

-- Does what the guide says for some steps, until they are done.
function walk.obey(world: any, steps: { string }, goal: any, rock: (free: { any }) -> any)
	local walked: Walked = { steps = {}, belts = 0, drills = 0, cash = nil, mended = 0 }
	for _ = 1, 10 do
		local preview = walk.preview(world)
		local asked = walk.ask(preview, steps, goal)
		if asked.step == nil then
			return
		end
		act(world, preview, asked, goal, steps, rock, walked)
	end
	error("the guide goes on and on")
end

-- Runs what is built for a while.
function walk.run(world: any, ticks: number)
	for _ = 1, ticks do
		world:stepPlot(1)
	end
end

-- Whether an item gets sold, and goes on being sold, once what is built now has had time to run.
function walk.sells(world: any, item: string): boolean
	world:drainStats(1)
	for _ = 1, RUN_TICKS // LOOK_TICKS do
		walk.run(world, LOOK_TICKS)
		if world:drainStats(1).soldCount[item] then
			walk.run(world, GO_ON_TICKS)
			world:drainStats(1)
			walk.run(world, GO_ON_TICKS)
			return world:drainStats(1).soldCount[item] ~= nil
		end
	end
	return false
end

-- Follows the guide from one of layer 1's quests on, claiming each as it is met, until Sun Bars sell for one that asks
-- for them, with some cash, or enough for anything. Fails when a step can't be done or isn't what it says, when nothing
-- sells though the guide has nothing more to say, and after `limit` steps, not counting those to save up.
function walk.follow(world: any, quest: number, limit: number, rock: (free: { any }) -> any, cash: number?): Walked
	local walked: Walked = { steps = {}, belts = 0, drills = 0, cash = cash, mended = 0 }
	local function fail(why: string): never
		error(`{why}, on quest {quest}, after {table.concat(walked.steps, ", ")}`, 0)
	end
	local taken = 0
	local wantsDrills = false
	while true do
		local def = Content.quests[FLOOR][quest]
		local goal = def.goal
		local preview = walk.preview(world)
		if goal.kind == "have" and count(preview, goal.id, goal.tier) >= goal.count then
			quest += 1
			continue
		end
		local asked = walk.ask(preview, def.steps, goal, if walked.cash then { cash = walked.cash } else nil)
		local step = asked.step
		if step == nil or step.id == "watch" then
			if goal.kind == "have" then
				fail(`it says nothing with too few of a {goal.id}`)
			elseif not walk.sells(world, goal.item) then
				-- Then it goes by what Mend finds, such as old items on a Belt that jam a machine.
				local mended = mending.follow(world, { goal.item }, {
					knows = function()
						return false
					end,
					has = mending.has(FLOOR, quest),
					floors = FLOOR,
					standing = FLOOR,
				}, mending.random(quest + #walked.steps))
				table.move(mended.steps, 1, #mended.steps, #walked.steps + 1, walked.steps)
				walked.mended += 1
				if not mended.ok then
					fail(`{if step then step.id else "nothing"} is all it says and no {goal.item} sells: {mended.why}`)
				end
			end
			if quest >= FORGE_QUEST then
				return walked
			end
			quest += 1
			continue
		end
		if goal.kind == "have" and goal.id == "drill" and not wantsDrills then
			-- A Drill and a Belt for each, or two when one has to be turned.
			wantsDrills = true
			limit += 3 * goal.count
		end
		if SAVES[step.id] == nil then
			taken += 1
			if taken > limit then
				fail(`still {step.id}`)
			end
		end
		local ok, problem = pcall(function(): any
			act(world, preview, asked, goal, def.steps, rock, walked)
			return nil
		end)
		if not ok then
			fail(tostring(problem))
		end
	end
end

return walk
