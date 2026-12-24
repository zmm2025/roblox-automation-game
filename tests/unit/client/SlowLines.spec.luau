--!strict
-- A line that sells, however slowly, is never said to have stopped: real factories left alone for 20 minutes in the real
-- simulation, with the guide looking on.

local factories = require("./factories")
local harness = require("../../harness")
local kit = require("../build/kit")
local mending = require("./mending")
local place = require("../../place")

local Content = place.load("src/shared/content/Content")
local Stalled = place.load("src/client/guide/Stalled")

local describe, it, expect = harness.describe, harness.it, harness.expect
local N, E, S, W = kit.N, kit.E, kit.S, kit.W

local SECONDS = 1_200
local GEMS = mending.wanted({ kind = "sellTag", tag = "gem" })

local function optionsFor(factory: any, layer: number, quest: number): any
	return { knows = factory.knows, has = mending.has(layer, quest), floors = layer, standing = layer }
end

-- One Geode Drill and some Glowspore Drills on one Belt into a Sorter set to Geode, with a Geode Cracker in front of it and
-- a Forge at its side that can't keep up: the more Glowspore, the longer from one Gem to the next.
local function gems(drills: number): any
	local factory = factories.by(2, 3, {})
	local commands: { any } = {}
	local function put(typeId: string, x: number, z: number, rot: number, config: number?)
		table.insert(
			commands,
			{ kind = "Place", typeId = typeId, floor = 2, x = x, z = z, rot = rot, tier = 1, config = config }
		)
	end
	local function belts(x: number, z: number, rot: number, count: number)
		for index = 0, count - 1 do
			put("belt", x + ({ 0, 1, 0, -1 })[rot + 1] * index, z + ({ -1, 0, 1, 0 })[rot + 1] * index, rot)
		end
	end
	put("drill", 6, 3, E)
	belts(8, 3, S, 6)
	put("sorter", 8, 9, S, factory.world.catalog.itemIndex.geode)
	put("cracker", 8, 10, E)
	belts(10, 10, S, 12)
	put("forge", 9, 8, E)
	belts(11, 8, S, 14)
	-- Each joins further on, and the Belt is full, so every one of them takes half of what is left of it for the Geodes.
	for index, rock in { { 13, 5, W }, { 2, 7, E }, { 5, 11, N }, { 16, 8, N }, { 19, 4, N } } do
		if index <= drills then
			put("drill", rock[1], rock[2], rock[3])
		end
	end
	belts(12, 5, W, 4)
	belts(4, 7, E, 4)
	belts(5, 10, N, 2)
	belts(5, 8, E, 3)
	belts(16, 7, W, 8)
	belts(19, 3, W, 11)
	kit.apply(factory.world, commands)
	return factory
end

describe("a line that is only slow", function()
	for drills = 2, 5 do
		it(`gets no step for Gems behind a busy Sorter, with {drills} Glowspore Drills`, function()
			local factory = gems(drills)
			mending.run(factory.world, 1_200)
			factory.world:drainStats(1)
			local seen = mending.watch(factory.world, GEMS, optionsFor(factory, 2, 3), SECONDS, mending.stalled())
			expect(seen.sales > 10).toBe(true)
			if drills == 5 then
				-- Or this would show nothing.
				expect(seen.longest > Stalled.IDLE_SECONDS * 2).toBe(true)
			end
			expect(#seen.shown).toBe(0)
		end)
	end

	for layer in Content.quests do
		it(`gets no step on layer {layer}, whichever quest's`, function()
			local slowest = 0
			local seen: { [string]: boolean } = {}
			for quest, def in Content.quests[layer] do
				local goal = def.goal
				local key = goal.item or goal.tag
				if (goal.kind ~= "sell" and goal.kind ~= "sellTag") or seen[key] then
					continue
				end
				seen[key] = true
				local items = mending.wanted(goal)
				local factory = factories.by(layer, quest, mending.LEAN[items[1]])
				mending.run(factory.world, mending.WARM_TICKS)
				if not mending.sells(factory.world, items) then
					-- One that takes more than one of the balance player's lines: all of them, then.
					factory = factories.by(layer, quest)
					mending.run(factory.world, mending.WARM_TICKS)
				end
				factory.world:drainStats(1)
				local options = optionsFor(factory, layer, quest)
				local watched = mending.watch(factory.world, items, options, SECONDS, mending.stalled())
				expect(`{key} sells {watched.sales > 100}`).toBe(`{key} sells true`)
				expect(`{key} {watched.shown[1] and watched.shown[1].id}`).toBe(`{key} nil`)
				slowest = math.max(slowest, watched.longest)
			end
			expect(slowest >= 2).toBe(true)
		end)
	end

	-- The Belts were cleared, and only a little has come out of the Drill since when one of them goes too.
	it("gets no step while the last of it is still far down a long belt", function()
		local parts: { { any } } = { { "drill", 11, 17, S } }
		for x = 11, 3, -1 do
			table.insert(parts, { "belt" :: any, x, 19, W })
		end
		table.insert(parts, { "belt" :: any, 2, 19, S })
		for x = 2, 10 do
			table.insert(parts, { "belt" :: any, x, 20, E })
		end
		table.insert(parts, { "belt" :: any, 11, 20, S })
		table.insert(parts, { "belt" :: any, 11, 21, S })
		local world = kit.world(parts)
		local options: any = {
			knows = function()
				return false
			end,
			has = mending.has(1, 9),
			floors = 1,
			standing = 1,
		}
		mending.run(world, 600)
		world:drainStats(1)
		local stalled = mending.stalled()
		local items = { "sunstone_ore" }
		expect(mending.watch(world, items, options, 60, stalled).longest < Stalled.IDLE_SECONDS).toBe(true)
		kit.apply(world, { { kind = "ClearBelt", id = world:buildingAt(1, 1, 10, 19).id, whole = true } })
		mending.watch(world, items, options, 5, stalled, 60)
		kit.apply(world, { { kind = "Remove", id = world:buildingAt(1, 1, 11, 19).id } })
		options.built = 1
		local watched = mending.watch(world, items, options, 90, stalled, 65)
		-- Or this would show nothing.
		expect(watched.sales > 0 and watched.longest > Stalled.IDLE_SECONDS * 2).toBe(true)
		expect(watched.shown[1].id).toBe("draw_belt")
		expect(watched.shown[1].at > watched.last).toBe(true)
	end)

	-- What was made before it stopped still comes, and the last of it is what the quest counts next.
	it("gets a step only once the last of what is on its way has sold", function()
		for _, case in { { 1, 3 }, { 2, 3 }, { 3, 4 }, { 4, 4 }, { 5, 2 }, { 6, 2 } } do
			local layer, quest = case[1], case[2]
			local items = mending.wanted(Content.quests[layer][quest].goal)
			for index, kind in { "drill", "belt", "machine" } :: { any } do
				local factory = factories.by(layer, quest, mending.LEAN[items[1]])
				local world = factory.world
				mending.run(world, mending.WARM_TICKS)
				world:drainStats(1)
				local options = optionsFor(factory, layer, quest)
				local stalled = mending.stalled()
				mending.watch(world, items, options, 60, stalled)
				local what = mending.spoil(world, kind, mending.random(layer * 100 + index))
				options.built = 1
				local watched = mending.watch(world, items, options, 90, stalled, 60)
				if watched.last > 130 then
					-- It got sold some other way.
					continue
				end
				local first = watched.shown[1]
				local name = `{layer}.{quest} without {what}`
				expect(`{name} {first ~= nil}`).toBe(`{name} true`)
				expect(`{name} {first.at > watched.last} {first.at < watched.last + 15}`).toBe(`{name} true true`)
			end
		end
	end)
end)
