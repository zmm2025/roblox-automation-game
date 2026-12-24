--!strict
-- Does exactly what the guide says, from many broken factories on layer 1's real rocks, until the simulation sells Sun
-- Bars. It holds the steps, the places they mark and what the simulation makes of them to one another. The factories come
-- from a number, and are the same each time, so a rare fault here can't fail a change that has nothing to do with it. To
-- look for such faults, try as many other factories as you like. A failure says which numbers they came from.
--   GUIDE_RUNS=300 lune run tests/run GuideWalk                  300 numbers in a row, from a new one each time
--   GUIDE_SEED=1234 lune run tests/run GuideWalk                 only 1234
--   GUIDE_SEED=1234 GUIDE_RUNS=300 lune run tests/run GuideWalk  300 in a row, from 1234

local process = require("@lune/process")

local harness = require("../../harness")
local kit = require("../build/kit")
local place = require("../../place")
local walk = require("./walk")

local Flow = place.load("src/client/guide/Flow")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- The number for the check. This one's factories catch each of the faults that this test was written for.
local USUAL_SEED = 1
local RUNS = tonumber(process.env.GUIDE_RUNS or "")
local FIRST_SEED = tonumber(process.env.GUIDE_SEED or "") or if RUNS then os.time() % 1_000_000 else USUAL_SEED
-- The most failures of one test that are written out.
local MOST_SAID = 20

-- The most steps that one piece is mended in for a quest that only wants its Sun Bars: a new Drill, its Belt, and a Forge.
local MEND_STEPS = 3
-- And from a quest for 4 Drills, 2 Forges or 2 at Level 2 on: that quest's own steps too, with a Drill for each rock.
local QUEST_STEPS = 12
local ONLY_BARS = { [3] = true, [4] = true, [7] = true, [9] = true }
-- The most Belts for one way to the Core, right round an old line that is in the way.
local LINE_BELTS = 48
-- Long enough for everything on a line to be full.
local FULL_TICKS = 400

local ORE = { kind = "sell", item = "sunstone_ore", count = 20, by = "belt" }

-- Numbers from 1 to `most` that look random, the same for the same seed.
local seed = 0
local function random(most: number): number
	seed = (seed * 1_103_515_245 + 12_345) % 2_147_483_648
	return seed // 65_536 % most + 1
end

-- A test that starts from the seed, whichever others run, and goes on to the next seeds if there are more to try. It
-- says which ones it failed for.
local function walks(name: string, body: () -> ())
	it(name, function()
		local problems: { string } = {}
		for at = FIRST_SEED, FIRST_SEED + (RUNS or 1) - 1 do
			seed = at
			for index = 1, #name do
				seed = (seed * 31 + string.byte(name, index)) % 2_147_483_648
			end
			local ok, problem = pcall(body :: any)
			if not ok then
				table.insert(problems, `{problem} (GUIDE_SEED={at})`)
			end
		end
		if #problems > 0 then
			local said = table.concat(problems, "\n    ", 1, math.min(#problems, MOST_SAID))
			error(if RUNS then `{#problems} of {RUNS} failed, from {FIRST_SEED}:\n    {said}` else said, 0)
		end
	end)
end

-- The player may be nearest to any of them.
local function anyRock(free: { any }): any
	return free[random(#free)]
end

-- What `make` builds for a rock, which is the same each time: made once, then put up again from its layout.
local layouts: { [any]: { [string]: { any } } } = {}
local function kept(rock: any, name: string, make: () -> any): any
	local of = layouts[rock] or {}
	layouts[rock] = of
	if of[name] == nil then
		of[name] = make():layout(1)
	end
	local commands: { any } = {}
	for _, piece in of[name] do
		local put: any = { kind = "Place" }
		for key, value in piece do
			put[key] = value
		end
		table.insert(commands, put)
	end
	local world = walk.world()
	kit.apply(world, commands)
	return world
end

-- A line that gets nowhere near a Forge: a Drill on a rock with its Belts to the Core, as the guide has them laid.
local function oreLine(rock: any): any
	return kept(rock, "ore", function()
		local world = walk.world()
		walk.put(world, "drill", rock.x, rock.z)
		walk.obey(world, { "drill", "belt" }, ORE, anyRock)
		return world
	end)
end

-- The same with a Forge: in front of the Drill, where the guide puts it, or anywhere along the Belts that all of the ore
-- goes through.
local function barLine(rock: any): any
	local belts: { any } = {}
	if random(2) == 1 then
		for _, piece in oreLine(rock):layout(1) do
			if piece.typeId == "belt" then
				table.insert(belts, piece)
			end
		end
	end
	while #belts > 0 do
		local at = table.remove(belts, random(#belts)) :: any
		local world = oreLine(rock)
		local isPut = pcall(walk.put, world, "forge", at.x, at.z)
		local survey = Flow.survey(walk.preview(world), 1)
		if isPut and survey.bars == "whole" and survey.both == 0 then
			return world
		end
	end
	return kept(rock, "bars", function()
		local world = walk.world()
		walk.put(world, "drill", rock.x, rock.z)
		walk.follow(world, 3, MEND_STEPS, anyRock)
		return world
	end)
end

-- The buildings of a type, or all of them, in the order they were built.
local function piecesOf(world: any, typeId: string?): { any }
	local pieces: { any } = {}
	walk.preview(world):each(function(building)
		if building.id > 0 and (typeId == nil or building.typeId == typeId) then
			table.insert(pieces, building)
		end
	end)
	table.sort(pieces, function(a, b)
		return a.id < b.id
	end)
	return pieces
end

local function sell(world: any, piece: any)
	kit.apply(world, { { kind = "Remove", id = piece.id } })
end

local function pause(world: any, piece: any)
	kit.apply(world, { { kind = "Pause", id = piece.id, paused = true } })
end

local function turn(world: any, piece: any)
	local move: any = { kind = "Move", id = piece.id, floor = 1, x = piece.x, z = piece.z }
	move.rot = (piece.rot + random(3)) % 4
	kit.apply(world, { move })
end

-- Follows the guide, and fails when it has more Belts laid than what was changed is worth.
local function mend(world: any, quest: number, limit: number, belts: number, cash: number?): walk.Walked
	local walked = walk.follow(world, quest, limit, anyRock, cash)
	local most = belts + walked.drills * LINE_BELTS
	if walked.belts > most then
		error(`{walked.belts} Belts for what {most} would do, on quest {quest}: {table.concat(walked.steps, ", ")}`)
	end
	return walked
end

describe("following the guide to the letter", function()
	for index, rock in walk.ROCKS do
		-- One to three pieces sold, turned or paused, from a line that is new or has run for a while, with cash or none.
		walks(`sells Sun Bars again whatever is done to the line of rock {index}`, function()
			for quest = 2, 9 do
				local world = if quest == 2 then oreLine(rock) else barLine(rock)
				if random(2) == 1 then
					walk.run(world, FULL_TICKS)
				end
				local changes = random(3)
				local belts = 0
				for _ = 1, changes do
					local pieces = piecesOf(world)
					local piece = pieces[random(#pieces)]
					local how = if piece == nil then 0 else random(6)
					if how == 0 then
						break
					elseif how == 1 and piece.typeId ~= "belt" then
						pause(world, piece)
					elseif how == 2 then
						turn(world, piece)
						belts += LINE_BELTS
					else
						sell(world, piece)
						-- With two holes, the way may go round what is left between them.
						belts += if piece.typeId ~= "belt" then 0 elseif changes == 1 then 1 else LINE_BELTS
					end
				end
				local most = if ONLY_BARS[quest] then MEND_STEPS + (changes - 1) * 2 else QUEST_STEPS
				mend(world, quest, most, belts, if random(3) == 1 then 0 else nil)
			end
		end)
	end

	walks("puts back one Belt, or the Forge, in one step", function()
		for _, rock in walk.ROCKS do
			for _, typeId in { "belt", "forge" } do
				local world = barLine(rock)
				local pieces = piecesOf(world, typeId)
				if #pieces > 0 then
					sell(world, pieces[random(#pieces)])
					mend(world, 4, 1, if typeId == "belt" then 1 else 0)
				end
			end
		end
	end)

	walks("starts again from nothing, with no cash", function()
		for quest = 2, 9 do
			mend(walk.world(), quest, QUEST_STEPS, 0, 0)
		end
	end)

	walks("isn't put off by a Forge that nothing goes into", function()
		for _, quest in { 2, 3, 6, 7 } do
			local world = walk.world()
			-- As good as at the Core.
			walk.put(world, "forge", 15, 19)
			local rock = anyRock(walk.ROCKS)
			walk.put(world, "drill", rock.x, rock.z)
			-- From the Drill, from the Forge, and into the Forge.
			mend(world, quest, QUEST_STEPS, LINE_BELTS * 3)
		end
	end)

	-- It named the paused one, with the arrow on the other. `walk` fails on that.
	walks("names the machine that the arrow is on, with one line paused and another jammed", function()
		local jams = 0
		for _, rock in walk.ROCKS do
			local world = barLine(rock)
			for _, belt in piecesOf(world, "belt") do
				-- Behind the first, where Sun Bars come to it.
				if Flow.survey(walk.preview(world), 1).clash == nil then
					pcall(walk.put, world, "forge", belt.x, belt.z)
				end
			end
			local at = anyRock(Flow.freeNodes(walk.preview(world), 1))
			walk.put(world, "drill", at.x, at.z)
			local preview = walk.preview(world)
			local mark = Flow.mark(preview, 1, Flow.survey(preview, 1), "ownPath")
			if mark and mark.path then
				walk.lay(world, mark.path)
			end
			local drills = piecesOf(world, "drill")
			pause(world, drills[#drills])
			jams += if Flow.survey(walk.preview(world), 1).clash then 1 else 0
			mend(world, 4, QUEST_STEPS, LINE_BELTS * 3)
		end
		expect(jams > 0).toBe(true)
	end)

	walks("doesn't ask for a Belt that there is no way for", function()
		-- An idle Forge that is as good as at the Core, and a Drill with a Belt from both of its cells.
		for _, quest in { 3, 4, 7 } do
			local world = walk.world()
			walk.put(world, "forge", 15, 19)
			walk.put(world, "drill", 11, 17)
			for z = 19, 21 do
				for x = 11, 12 do
					walk.put(world, "belt", x, z)
				end
			end
			local survey = Flow.survey(walk.preview(world), 1)
			expect(survey.ore).toBe("whole")
			mend(world, quest, MEND_STEPS, LINE_BELTS)
		end
	end)

	it("sells Sun Bars again from a paused machine, and from a second Forge behind the first", function()
		for _, quest in { 3, 4, 7, 9 } do
			for _, typeId in { "drill", "forge" } do
				local world = barLine(walk.ROCKS[1])
				pause(world, piecesOf(world, typeId)[1])
				expect(table.concat(walk.follow(world, quest, 1, anyRock).steps, " ")).toBe("resume_part")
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
			expect(table.concat(walk.follow(world, quest, 2, anyRock).steps, " ")).toBe("clash_part join_forge")
		end
	end)
end)
