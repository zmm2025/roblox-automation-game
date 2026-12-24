--!strict
-- Does exactly what the guide says, from many broken factories on layer 1's real rocks, until the simulation sells Sun
-- Bars. It holds the steps, the places they mark and what the simulation makes of them to one another.

local harness = require("../../harness")
local kit = require("../build/kit")
local walk = require("./walk")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- The most steps that a line is mended in for a quest that only wants its Sun Bars: a new Drill, its Belt, and a Forge.
local MEND_STEPS = 3
-- And from a quest for 4 Drills, 2 Forges or 2 at Level 2 on: that quest's own steps too, with a Drill for each rock.
local QUEST_STEPS = 12
local ONLY_BARS = { [3] = true, [4] = true, [7] = true, [9] = true }

-- Numbers from 1 to `most` that look random, the same each time the tests run.
local seed = 0
local function random(most: number): number
	seed = (seed * 1_103_515_245 + 12_345) % 2_147_483_648
	return seed // 65_536 % most + 1
end

-- The player may be nearest to any of them.
local function anyRock(free: { any }): any
	return free[random(#free)]
end

-- The line that the guide itself has a new player build from a rock, as what is on the plot.
local function lineFrom(rock: any, quest: number): { any }
	local world = walk.world()
	walk.put(world, "drill", rock.x, rock.z)
	if quest == 2 then
		local goal = { kind = "sell", item = "sunstone_ore", count = 20, by = "belt" }
		walk.obey(world, { "drill", "belt" }, goal, anyRock)
	else
		walk.follow(world, 3, MEND_STEPS, anyRock)
	end
	return world:layout(1)
end

local function build(line: { any }): any
	local world = walk.world()
	local commands: { any } = {}
	for _, piece in line do
		local place: any = { kind = "Place" }
		for key, value in piece do
			place[key] = value
		end
		table.insert(commands, place)
	end
	kit.apply(world, commands)
	return world
end

-- The ids of everything built, in order.
local function piecesOf(world: any): { number }
	local ids: { number } = {}
	walk.preview(world):each(function(building)
		if building.id > 0 then
			table.insert(ids, building.id)
		end
	end)
	table.sort(ids)
	return ids
end

describe("following the guide to the letter", function()
	-- With a Forge in front of the Drill and without, that is two whole lines from each rock.
	for index, rock in walk.ROCKS do
		it(`sells Sun Bars again whatever is sold from the line of rock {index}`, function()
			for quest = 2, 9 do
				local world = build(lineFrom(rock, quest))
				local ids = piecesOf(world)
				kit.apply(world, { { kind = "Remove", id = ids[random(#ids)] } })
				local most = if ONLY_BARS[quest] then MEND_STEPS else QUEST_STEPS
				expect(#walk.follow(world, quest, most, anyRock) <= most).toBe(true)
			end
		end)
	end

	it("sells Sun Bars again from a paused machine, and from a second Forge behind the first", function()
		for _, quest in { 3, 4, 7, 9 } do
			for _, typeId in { "drill", "forge" } do
				local world = build(lineFrom(walk.ROCKS[1], quest))
				for _, id in piecesOf(world) do
					if walk.preview(world):building(id).typeId == typeId then
						kit.apply(world, { { kind = "Pause", id = id, paused = true } })
					end
				end
				expect(table.concat(walk.follow(world, quest, 1, anyRock), " ")).toBe("resume_part")
			end
			local world = walk.world()
			walk.put(world, "drill", 6, 16)
			walk.put(world, "forge", 6, 18)
			walk.put(world, "forge", 6, 20)
			kit.apply(world, {
				{ kind = "Place", typeId = "belt", floor = 1, x = 7, z = 22, rot = kit.E, tier = 1 },
				{ kind = "Place", typeId = "belt", floor = 1, x = 8, z = 22, rot = kit.E, tier = 1 },
				{ kind = "Place", typeId = "belt", floor = 1, x = 9, z = 22, rot = kit.E, tier = 1 },
			})
			expect(walk.sells(world, "sunstone_bar")).toBe(false)
			expect(table.concat(walk.follow(world, quest, 2, anyRock), " ")).toBe("clash_part join_forge")
		end
	end)
end)
