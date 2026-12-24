--!strict
-- What the guide makes of real layouts on floor 1: how the Drills and Forges are joined up, and where to point.

local harness = require("../../harness")
local kit = require("../build/kit")
local place = require("../../place")
local walk = require("./walk")

local Flow = place.load("src/client/guide/Flow")
local Preview = place.load("src/client/build/Preview")
local Spot = place.load("src/client/build/Spot")

local describe, it, expect = harness.describe, harness.it, harness.expect
local E, S = kit.E, kit.S

local BARS = { kind = "sell", item = "sunstone_bar", count = 10 }
-- What a Sorter for Sun Bars is set to.
local BAR: number = kit.world({}).catalog.itemIndex.sunstone_bar
local TWO_FORGES = { kind = "have", id = "forge", count = 2 }

-- The tutorial's Drill, belted straight down to the Core.
local LINE: kit.Entries = {
	{ "drill", 11, 17, S },
	{ "belt", 12, 19, S },
	{ "belt", 12, 20, S },
	{ "belt", 12, 21, S },
}

local function with(more: kit.Entries): kit.Entries
	local all = table.clone(LINE)
	table.move(more, 1, #more, #all + 1, all)
	return all
end

-- What the guide says for a quest's steps with this built, and cash for anything, and what it marks.
local function stepFor(preview: any, steps: { string }, goal: any): (any, any)
	local asked = walk.ask(preview, steps, goal)
	return asked.step, Flow.mark(preview, 1, asked.survey, asked.step and asked.step.target)
end

local function cellsOf(path: { any }): string
	local list = {}
	for _, cell in path do
		table.insert(list, `{cell.x},{cell.z}`)
	end
	return table.concat(list, " ")
end

-- What the Core gets in two minutes, once the line has filled up.
local function sold(entries: kit.Entries): number
	local world = kit.world(entries)
	for tick = 1, 2_400 do
		world:stepPlot(1)
		if tick == 1_200 then
			world:drainStats(1)
		end
	end
	return world:drainStats(1).soldValue
end

describe("a Forge put beside the line", function()
	it("is joined to the Core first, then given ore", function()
		local forge: kit.Entries = { { "forge", 7, 19, E } }
		local beside = with(forge)
		local preview = kit.preview(beside)
		local step, mark = stepFor(preview, { "forge", "watch" }, BARS)
		expect(step.id).toBe("join_forge")
		expect(mark.path).never.toBe(nil)

		local out: kit.Entries = {
			{ "belt", 9, 19, S },
			{ "belt", 9, 20, S },
			{ "belt", 9, 21, S },
			{ "belt", 9, 22, E },
		}
		table.move(out, 1, #out, #beside + 1, beside)
		preview = kit.preview(beside)
		step, mark = stepFor(preview, { "forge", "watch" }, BARS)
		expect(step.id).toBe("feed_forge")
		-- Out of the Drill's other side, round the Forge's own way out and in at the back.
		expect(cellsOf(mark.path)).toBe("11,19 10,19 10,18 9,18 8,18 8,19")
	end)

	it("is given ore by a way that its own bars don't get onto", function()
		-- The way went over 5,15, in front of the Forge: the bars came back in, the card had that Belt taken off, and marked
		-- the same way again.
		local world = walk.world()
		local entries: kit.Entries = { { "drill", 6, 16, kit.W }, { "forge", 4, 13, S }, { "belt", 4, 12, S } }
		for z = 15, 21 do
			table.insert(entries, { "belt", 4, z, S } :: { any })
		end
		for x = 4, 9 do
			table.insert(entries, { "belt", x, 22, E } :: { any })
		end
		local commands: { any } = {}
		for _, at in entries do
			table.insert(
				commands,
				{ kind = "Place", typeId = at[1], floor = 1, x = at[2], z = at[3], rot = at[4], tier = 1 }
			)
		end
		kit.apply(world, commands)
		local walked = walk.follow(world, 4, 3, function(free): any
			return free[1]
		end)
		expect(table.find(walked.steps, "clash_part")).toBe(nil)
	end)

	it("doesn't take the way from one that has ore and nowhere to send its bars", function()
		-- The left Forge has ore and no way out. The one by the Core has neither, and a shorter way.
		local preview = kit.preview({
			{ "drill", 6, 16, S },
			{ "forge", 6, 18, S },
			{ "forge", 15, 21, S },
		})
		local step, mark = stepFor(preview, { "forge", "watch" }, BARS)
		expect(step.id).toBe("join_forge")
		expect(mark.path[1].x < 10).toBe(true)
		expect(mark.path[1].z).toBe(20)
	end)
end)

describe("a belt that ends where no belt can go on", function()
	it("has its last Belt turned, which there is room for", function()
		-- Each Belt goes past both cells the Drill sends to, so there is no starting again from the Drill either.
		local overEdge: kit.Entries = {
			{ "drill", 18, 9, E },
			{ "belt", 20, 9, S },
			{ "belt", 20, 10, E },
			{ "belt", 21, 10, E },
			{ "belt", 22, 10, E },
			{ "belt", 23, 10, E },
		}
		local intoRock: kit.Entries = {
			{ "drill", 11, 5, S },
			{ "belt", 11, 7, E },
			{ "belt", 12, 7, E },
			{ "belt", 13, 7, S },
			{ "belt", 13, 8, S },
			{ "belt", 13, 9, E },
			{ "belt", 14, 9, E },
			{ "belt", 15, 9, E },
			{ "belt", 16, 9, E },
			{ "belt", 17, 9, E },
		}
		for _, at in { { entries = overEdge, x = 23, z = 10 }, { entries = intoRock, x = 17, z = 9 } } do
			local preview = kit.preview(at.entries)
			local step, mark = stepFor(
				preview,
				{ "drill", "belt", "watch" },
				{ kind = "sell", item = "sunstone_ore", count = 20, by = "belt" }
			)
			expect(`{step.id} {step.part}`).toBe("turn_part belt")
			expect(`{mark.building.x},{mark.building.z}`).toBe(`{at.x},{at.z}`)
		end
	end)
end)

describe("a line that something waits on", function()
	it("isn't joined by a Belt, though some of what is on it gets sold", function()
		-- The Splitter sends ore to the Core, and along a Belt to a Geode Cracker, which can't use it.
		local entries: kit.Entries = {
			{ "drill", 16, 16, S },
			{ "belt", 14, 19, S },
			{ "splitter", 14, 20, S },
			{ "belt", 15, 20, E },
			{ "cracker", 16, 20, E },
			{ "belt", 14, 21, S },
			{ "belt", 14, 22, kit.W },
		}
		local _, mark = stepFor(kit.preview(entries), { "belt" }, { kind = "sell", count = 5 })
		local last = mark.path[#mark.path]
		expect(last.x == 14 and last.z <= 20).toBe(false)
	end)

	it("isn't what a place for a Forge makes of it", function()
		-- The way folds back past itself, with the floor full round it. The one place with room for a Forge has its bars
		-- come back into it.
		local way = {
			{ 7, 18, S },
			{ 7, 19, S },
			{ 7, 20, S },
			{ 7, 21, E },
			{ 8, 21, E },
			{ 9, 21, kit.N },
			{ 9, 20, kit.N },
			{ 9, 19, kit.W },
			{ 8, 19, kit.N },
			{ 8, 18, kit.N },
			{ 8, 17, kit.N },
			{ 8, 16, kit.N },
		}
		for x = 8, 13 do
			table.insert(way, { x, 15, E })
		end
		for z = 15, 21 do
			table.insert(way, { 14, z, S })
		end
		table.insert(way, { 14, 22, kit.W })
		local entries: kit.Entries = { { "drill", 6, 16, S } }
		local taken: { [string]: boolean } = {}
		for _, at in way do
			taken[`{at[1]},{at[2]}`] = true
			table.insert(entries, { "belt", at[1], at[2], at[3] } :: { any })
		end
		local world = kit.world(entries)
		for x = 4, 15 do
			for z = 14, 22 do
				local isFree = not taken[`{x},{z}`] and Spot.check(walk.preview(world), "splitter", 1, x, z, kit.N)
				if isFree then
					kit.apply(
						world,
						{ { kind = "Place", typeId = "splitter", floor = 1, x = x, z = z, rot = kit.N, tier = 1 } }
					)
				end
			end
		end
		local preview = walk.preview(world)
		expect(Flow.survey(preview, 1).ore).toBe("whole")
		expect(Flow.forgeSpot(preview, 1)).toBe(nil)
	end)
end)

describe("a second Forge for a line that has one", function()
	local FORGED: kit.Entries = {
		{ "drill", 11, 17, S },
		{ "forge", 11, 19, S },
		{ "belt", 12, 21, S },
	}

	it("isn't asked for on the Belt", function()
		local preview = kit.preview(FORGED)
		expect(Flow.forgeSpot(preview, 1, nil, true)).toBe(nil)
		expect(stepFor(preview, { "forge" }, TWO_FORGES).id).toBe("place_drill")
		-- A line of raw ore is a place for one.
		expect(stepFor(kit.preview(LINE), { "forge" }, TWO_FORGES).id).toBe("place_forge")
	end)

	it("goes on a new Drill's line, whose Belt starts at that Drill", function()
		local more = table.clone(FORGED)
		local drill: kit.Entries = { { "drill", 16, 16, S } }
		table.move(drill, 1, 1, #more + 1, more)
		local preview = kit.preview(more)
		local step, mark = stepFor(preview, { "forge" }, TWO_FORGES)
		expect(step.id).toBe("draw_belt")
		local path = mark.path
		expect(path[1].x >= 16 and path[1].z == 18).toBe(true)

		for index = 1, #path - 1 do
			local from, to = path[index], path[index + 1]
			local rot = if to.x > from.x then E elseif to.x < from.x then kit.W elseif to.z > from.z then S else kit.N
			local belt: kit.Entries = { { "belt", from.x, from.z, rot } }
			table.move(belt, 1, 1, #more + 1, more)
		end
		preview = kit.preview(more)
		expect(stepFor(preview, { "forge" }, TWO_FORGES).id).toBe("place_forge")
	end)

	-- Why it matters: the second gets Sun Bars, which it can't use, and everything behind it stops.
	it("would stop the line there", function()
		local one: kit.Entries = {
			{ "drill", 6, 16, S },
			{ "forge", 6, 18, S },
			{ "belt", 7, 20, S },
			{ "belt", 7, 21, S },
			{ "belt", 7, 22, E },
			{ "belt", 8, 22, E },
			{ "belt", 9, 22, E },
		}
		local two: kit.Entries = {
			{ "drill", 6, 16, S },
			{ "forge", 6, 18, S },
			{ "forge", 6, 20, S },
			{ "belt", 7, 22, E },
			{ "belt", 8, 22, E },
			{ "belt", 9, 22, E },
		}
		expect(Flow.survey(kit.preview(one), 1).bars).toBe("whole")
		expect(sold(one) > 0).toBe(true)
		expect(sold(two)).toBe(0)
	end)
end)

describe("a Forge taken out of a line", function()
	-- Right in front of its Drill, it leaves a gap of two cells. The guide marked a place one cell further on, where it
	-- touches a Belt, with an empty cell before it.
	it("goes back where it was, in front of its Drill", function()
		local left: kit.Entries = { { "drill", 11, 17, S }, { "belt", 12, 21, S } }
		local spot = Flow.forgeSpot(kit.preview(left), 1)
		expect(`{spot.x},{spot.z}`).toBe("11,19")
		expect(spot.onBelt).toBe(false)
		expect(stepFor(kit.preview(left), { "forge" }, BARS).id).toBe("place_forge_drill")
	end)

	it("takes all of its Drill's ore, and not half of it", function()
		-- Half across, the ore out of the Drill's other side goes on being sold as it is.
		local both: kit.Entries = {
			{ "drill", 11, 17, S },
			{ "belt", 11, 19, S },
			{ "belt", 11, 20, S },
			{ "belt", 11, 21, S },
			{ "belt", 12, 19, S },
			{ "belt", 12, 20, S },
			{ "belt", 12, 21, S },
		}
		local spot = Flow.forgeSpot(kit.preview(both), 1)
		expect(`{spot.x},{spot.z}`).toBe("11,19")
		local half: kit.Entries = {
			{ "drill", 11, 17, S },
			{ "forge", 12, 19, S },
			{ "belt", 11, 19, S },
			{ "belt", 11, 20, S },
			{ "belt", 11, 21, S },
			{ "belt", 12, 21, S },
		}
		local whole: kit.Entries = { { "drill", 11, 17, S }, { "forge", 11, 19, S }, { "belt", 12, 21, S } }
		expect(sold(half) < sold(whole)).toBe(true)
	end)

	it("never goes where it gets no ore while there is a place where it does", function()
		-- No Belt is anywhere near this Drill, and a few lie by the Core.
		local far: kit.Entries = { { "drill", 6, 16, S }, { "belt", 15, 21, S }, { "belt", 15, 22, kit.W } }
		local spot = Flow.forgeSpot(kit.preview(far), 1)
		expect(`{spot.x},{spot.z}`).toBe("6,18")
	end)
end)

describe("a Belt from the Drill", function()
	it("is marked from the Drill, whatever a Forge has free", function()
		-- An idle Forge that is as good as at the Core, and a Drill with no Belt.
		local preview = kit.preview({ { "forge", 15, 18, S }, { "drill", 6, 16, S } })
		local ANY: any = { kind = "sell", item = "sunstone_ore", count = 5 }
		for name, goal in { forge = TWO_FORGES, belt = ANY } :: { [string]: any } do
			local step, mark = stepFor(preview, { name }, goal)
			expect(step.id).toBe("draw_belt")
			expect(mark.path[1].z).toBe(18)
			expect(mark.path[1].x <= 7).toBe(true)
		end
	end)

	it("is one cell for one missing Belt, wherever it was", function()
		local whole: kit.Entries = {
			{ "drill", 6, 16, S },
			{ "belt", 7, 18, S },
			{ "belt", 7, 19, S },
			{ "forge", 7, 20, S },
			{ "belt", 8, 22, E },
			{ "belt", 9, 22, E },
		}
		expect((stepFor(kit.preview(whole), { "forge" }, BARS))).toBe(nil)
		for index, id in { [2] = "feed_forge", [3] = "feed_forge", [5] = "join_forge", [6] = "join_forge" } do
			local broken = table.clone(whole)
			local gone = table.remove(broken, index) :: any
			local step, mark = stepFor(kit.preview(broken), { "forge" }, BARS)
			expect(step.id).toBe(id)
			expect(#mark.path).toBe(2)
			expect(`{mark.path[1].x},{mark.path[1].z}`).toBe(`{gone[2]},{gone[3]}`)
		end
	end)

	it("doesn't join a Belt that takes nothing from that side, or leads nowhere", function()
		-- The nearest Belt runs away from the Core and ends.
		local preview = kit.preview({ { "drill", 11, 17, S }, { "belt", 10, 19, kit.W }, { "belt", 9, 19, kit.W } })
		local _, mark = stepFor(preview, { "belt" }, { kind = "sell", count = 5 })
		expect(mark.path[#mark.path].z >= 22).toBe(true)
	end)
end)

describe("two Drills on one Belt", function()
	-- In front of one Drill it took the ore of only that one, and one Forge has time for both.
	it("get a Forge where the ore of both goes through it", function()
		local world = walk.world()
		local function nothing(_free: { any }): any
			error("no Drill is asked for")
		end
		for _, at in { { x = 3, z = 10 }, { x = 6, z = 16 } } do
			walk.put(world, "drill", at.x, at.z)
			local preview = walk.preview(world)
			local mark = Flow.mark(preview, 1, Flow.survey(preview, 1), "beltPath")
			if mark and mark.path then
				walk.lay(world, mark.path)
			end
		end
		expect(#Flow.survey(walk.preview(world), 1).loose).toBe(0)
		walk.obey(world, { "forge" }, BARS, nothing)
		local survey = Flow.survey(walk.preview(world), 1)
		expect(#survey.forges).toBe(1)
		expect(survey.forged).toBe(2)
		expect(survey.both).toBe(0)
	end)
end)

describe("a machine that faces the wrong way", function()
	it("is turned round when it is a Forge that faces its own Drill", function()
		local facing: kit.Entries = { { "drill", 11, 17, S }, { "forge", 11, 19, kit.N }, { "belt", 12, 21, S } }
		-- The card said to belt it to the Core Drill, or to drag a Belt from the Drill, and there was no way for either.
		for name, goal in { forge = BARS, belt = BARS, upgrade = TWO_FORGES } :: { [string]: any } do
			local step, mark = stepFor(kit.preview(facing), { name }, goal)
			expect(step.id).toBe("turn_part")
			expect(step.part).toBe("forge")
			expect(mark.building.typeId).toBe("forge")
		end
		local turned = table.clone(facing)
		turned[2] = { "forge", 11, 19, S }
		expect((stepFor(kit.preview(turned), { "forge" }, BARS))).toBe(nil)
	end)

	it("is turned round when it is a Drill that faces a wall", function()
		-- Right up against the front of a Generator, which takes nothing from there.
		local shut: kit.Entries = { { "drill", 16, 16, S }, { "generator", 16, 18, kit.N } }
		local step, mark = stepFor(kit.preview(shut), { "belt" }, BARS)
		expect(`{step.id} {step.part}`).toBe("turn_part drill")
		expect(`{mark.building.x},{mark.building.z}`).toBe("16,16")
	end)
end)

describe("a Geode Cracker's Belt", function()
	-- Geodes from a Drill on floor 2's rock at 6,3, and a Glowspore Drill at 8,12 with a Belt to the Core.
	local function floor2(more: kit.Entries): any
		local entries: kit.Entries = {
			{ "drill", 6, 3, S, 1, 2 },
			{ "cracker", 6, 5, S, 1, 2 },
			{ "drill", 8, 12, S, 1, 2 },
			{ "belt", 9, 14, E, 1, 2 },
			{ "belt", 10, 14, E, 1, 2 },
			{ "belt", 11, 14, S, 1, 2 },
		}
		for z = 15, 21 do
			table.insert(entries, { "belt", 11, z, S, 1, 2 } :: { any })
		end
		table.move(more, 1, #more, #entries + 1, entries)
		return kit.preview(entries)
	end
	local function pathOf(preview: any): { any }
		return Flow.pathFrom(preview, 2, { preview:at(2, 6, 5) }, { "geode" })
	end

	it("has a way of its own to the Core, past a Belt that is in use", function()
		local path = pathOf(floor2({}))
		-- The Core's own top edge: nothing on the way was joined.
		expect(path[#path].z >= 22).toBe(true)
	end)

	it("doesn't join an empty Belt that leads onto one in use", function()
		local empty: kit.Entries = { { "belt", 10, 13, S, 1, 2 }, { "belt", 10, 12, S, 1, 2 } }
		local path = pathOf(floor2(empty))
		expect(path[#path].z >= 22).toBe(true)
	end)

	it("joins that one when there is no other way", function()
		-- Belts in use from wall to wall.
		local wall: kit.Entries = {}
		for x = 0, 23 do
			if x ~= 11 then
				table.insert(wall, { "belt", x, 18, if x < 11 then E else kit.W, 1, 2 } :: { any })
			end
		end
		local path = pathOf(floor2(wall))
		expect(path[#path].z < 22).toBe(true)
	end)
end)

describe("a line that is all there and sells nothing", function()
	local FORGED: kit.Entries = {
		{ "drill", 11, 17, S },
		{ "forge", 11, 19, S },
		{ "belt", 12, 21, S },
	}

	it("has what is paused on it set going again", function()
		for _, typeId in { "drill", "forge" } do
			local world = kit.world(FORGED)
			local id = 0
			Preview.new(world, 1):each(function(building)
				id = if building.typeId == typeId then building.id else id
			end)
			kit.apply(world, { { kind = "Pause", id = id, paused = true } })
			for _, steps in { { "forge", "watch" }, { "forge" }, { "belt" } } do
				local step, mark = stepFor(Preview.new(world, 1), steps, BARS)
				expect(step.id).toBe("resume_part")
				expect(step.part).toBe(typeId)
				expect(mark.building.id).toBe(id)
			end
			kit.apply(world, { { kind = "Pause", id = id, paused = false } })
			expect((stepFor(Preview.new(world, 1), { "forge" }, BARS))).toBe(nil)
		end
	end)

	it("says nothing of a pause while another line runs", function()
		local two = table.clone(FORGED)
		local more: kit.Entries = {
			{ "drill", 6, 16, S },
			{ "forge", 6, 18, S },
			{ "belt", 7, 20, S },
			{ "belt", 7, 21, S },
			{ "belt", 7, 22, E },
			{ "belt", 8, 22, E },
			{ "belt", 9, 22, E },
		}
		table.move(more, 1, #more, #two + 1, two)
		local world = kit.world(two)
		local first = Preview.new(world, 1):at(1, 11, 17)
		kit.apply(world, { { kind = "Pause", id = first.id, paused = true } })
		expect((stepFor(Preview.new(world, 1), { "forge" }, BARS))).toBe(nil)
	end)

	it("has a second Forge behind the first moved", function()
		local preview = kit.preview({
			{ "drill", 6, 16, S },
			{ "forge", 6, 18, S },
			{ "forge", 6, 20, S },
			{ "belt", 7, 22, E },
			{ "belt", 8, 22, E },
			{ "belt", 9, 22, E },
		})
		local step, mark = stepFor(preview, { "forge", "watch" }, BARS)
		expect(step.id).toBe("clash_part")
		expect(step.part).toBe("forge")
		expect(`{mark.building.x},{mark.building.z}`).toBe("6,20")
		expect(Flow.survey(preview, 1).clash.item).toBe("sunstone_bar")
	end)

	-- The card said "This Drill can't use Sun Bars", with the arrow on a Forge.
	it("names the machine that the arrow is on, with one line paused and another jammed", function()
		local two = with({
			{ "drill", 6, 16, S },
			{ "forge", 6, 18, S },
			{ "forge", 6, 20, S },
			{ "belt", 7, 22, E },
			{ "belt", 8, 22, E },
			{ "belt", 9, 22, E },
		})
		local world = kit.world(two)
		kit.apply(world, { { kind = "Pause", id = Preview.new(world, 1):at(1, 11, 17).id, paused = true } })
		local preview = Preview.new(world, 1)
		local step, mark = stepFor(preview, { "forge" }, BARS)
		expect(step.id).toBe("clash_part")
		expect(step.part).toBe("forge")
		expect(`{mark.building.x},{mark.building.z}`).toBe("6,20")
		-- The ore is only held up by the pause.
		step, mark = stepFor(preview, { "belt" }, BARS)
		expect(step.id).toBe("resume_part")
		expect(step.part).toBe("drill")
		expect(`{mark.building.x},{mark.building.z}`).toBe("11,17")
	end)

	it("has the Belt taken off that leads a Forge's own bars back into it", function()
		local loop: kit.Entries = {
			{ "drill", 11, 17, S },
			{ "forge", 11, 19, S },
			{ "belt", 12, 21, E },
			{ "belt", 13, 21, E },
			{ "belt", 14, 21, kit.N },
			{ "belt", 14, 20, kit.W },
			{ "belt", 13, 20, kit.W },
			-- So that nothing gets out of the other side.
			{ "belt", 11, 21, kit.N },
		}
		local step, mark = stepFor(kit.preview(loop), { "forge" }, BARS)
		expect(step.id).toBe("clash_part")
		expect(step.part).toBe("belt")
		expect(`{mark.building.x},{mark.building.z}`).toBe("13,20")
	end)

	-- The way to the Forge went over the cell that its own Belt ends at, which led the bars back in. The card had the Belt
	-- there taken off, and then asked for it again, for ever.
	it("has ore led to a Forge past the end of the Forge's own Belts", function()
		local world = kit.world({
			{ "drill", 16, 16, S },
			{ "forge", 19, 19, kit.W },
			{ "belt", 18, 19, kit.N },
			{ "belt", 18, 20, kit.W },
			{ "belt", 17, 20, kit.W },
			{ "belt", 16, 20, kit.W },
			{ "belt", 15, 20, kit.W },
			{ "belt", 14, 20, kit.W },
			{ "belt", 13, 20, S },
			{ "belt", 13, 21, S },
		})
		local step, mark = stepFor(Preview.new(world, 1), { "forge" }, BARS)
		expect(step.id).toBe("feed_forge")
		for _, cell in mark.path do
			expect(cell.x == 18 and cell.z == 18).toBe(false)
		end
		walk.lay(world, mark.path)
		expect((stepFor(Preview.new(world, 1), { "forge" }, BARS))).toBe(nil)
		expect(walk.sells(world, "sunstone_bar")).toBe(true)
	end)

	it("lets a Sorter keep the bars from a second Forge", function()
		-- Bars go straight on to the Core, and ore to the Forge on the left. Each line sells.
		local preview = kit.preview({
			{ "drill", 6, 16, S },
			{ "forge", 6, 18, S },
			{ "belt", 7, 20, S },
			{ "belt", 7, 21, E },
			{ "sorter", 8, 21, E, nil, nil, BAR },
			{ "belt", 9, 21, E },
			{ "belt", 10, 21, S },
			{ "forge", 8, 19, kit.N },
		})
		local survey = Flow.survey(preview, 1)
		expect(survey.clash).toBe(nil)
		expect(survey.bars).toBe("whole")
	end)
end)
