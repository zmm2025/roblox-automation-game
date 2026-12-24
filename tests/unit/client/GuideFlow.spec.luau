--!strict
-- What the guide makes of real layouts on floor 1: how the Drills and Forges are joined up, and where to point.

local harness = require("../../harness")
local kit = require("../build/kit")
local place = require("../../place")
local walk = require("./walk")

local Flow = place.load("src/client/guide/Flow")
local Preview = place.load("src/client/build/Preview")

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
	it("is pointed at where it stops", function()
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
		for _, at in { { entries = overEdge, x = 23, z = 10 }, { entries = intoRock, x = 18, z = 9 } } do
			local preview = kit.preview(at.entries)
			local step, mark = stepFor(
				preview,
				{ "drill", "belt", "watch" },
				{ kind = "sell", item = "sunstone_ore", count = 20, by = "belt" }
			)
			expect(step.id).toBe("draw_belt")
			expect(mark.path).toBe(nil)
			expect(`{mark.stop.x},{mark.stop.z}`).toBe(`{at.x},{at.z}`)
		end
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
