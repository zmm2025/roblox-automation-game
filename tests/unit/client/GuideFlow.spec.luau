--!strict
-- What the guide makes of real layouts on floor 1: how the Drills and Forges are joined up, and where to point.

local harness = require("../../harness")
local kit = require("../build/kit")
local place = require("../../place")

local Flow = place.load("src/client/guide/Flow")
local Steps = place.load("src/client/guide/Steps")

local describe, it, expect = harness.describe, harness.it, harness.expect
local E, S = kit.E, kit.S

local BARS = { kind = "sell", item = "sunstone_bar", count = 10 }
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

-- What the guide says for a quest's steps with this built, and cash for anything.
local function stepFor(preview: any, steps: { string }, goal: any): any
	local survey = Flow.survey(preview, 1)
	local _, step = Steps.current(steps, {
		goal = goal,
		left = goal.count,
		progress = 0,
		bag = 0,
		bagSize = 10,
		cash = 1_000,
		drillPrice = 10,
		forgePrice = 40,
		forgeSpot = Flow.forgeSpot(preview, 1) ~= nil,
		isHome = true,
		standing = 1,
		isBuilding = false,
		drills = #survey.drills,
		forges = #survey.forges,
		ore = survey.ore,
		bars = survey.bars,
		raw = survey.raw > 0,
		fed = survey.fed,
		joined = survey.hungry ~= nil,
		lower = 0,
		crafters = 0,
		lifts = 0,
		generators = 0,
	})
	return step, survey
end

describe("a Forge put beside the line", function()
	it("is joined to the Core first, then given ore", function()
		local beside = with({ { "forge", 7, 19, E } })
		local preview = kit.preview(beside)
		local step, survey = stepFor(preview, { "forge", "watch" }, BARS)
		expect(step.id).toBe("join_forge")
		expect(Flow.path(preview, 1, survey)).never.toBe(nil)

		table.insert(beside, { "belt", 9, 19, S })
		table.insert(beside, { "belt", 9, 20, S })
		table.insert(beside, { "belt", 9, 21, S })
		table.insert(beside, { "belt", 9, 22, E })
		preview = kit.preview(beside)
		step, survey = stepFor(preview, { "forge", "watch" }, BARS)
		expect(survey.bars).toBe("broken")
		expect(step.id).toBe("feed_forge")
		expect(survey.hungry.typeId).toBe("forge")
	end)

	it("doesn't take the way from one that has ore and nowhere to send its bars", function()
		-- The left Forge has ore and no way out. The one by the Core has neither, and a shorter way.
		local preview = kit.preview({
			{ "drill", 6, 16, S },
			{ "forge", 6, 18, S },
			{ "forge", 15, 21, S },
		})
		local survey = Flow.survey(preview, 1)
		local path = Flow.path(preview, 1, survey)
		expect(path[1].x < 10).toBe(true)
		expect(path[1].z).toBe(20)
		expect(survey.fed).toBe(true)
	end)
end)

describe("a belt that ends where no belt can go on", function()
	it("is pointed at where it stops", function()
		-- Off the edge of the floor, and into a rock. The Belt goes past both cells the Drill sends to, so there is no
		-- starting again from the Drill either.
		for _, at in
			{
				{
					entries = {
						{ "drill", 18, 9, E },
						{ "belt", 20, 9, S },
						{ "belt", 20, 10, E },
						{ "belt", 21, 10, E },
						{ "belt", 22, 10, E },
						{ "belt", 23, 10, E },
					},
					x = 23,
					z = 10,
				},
				{
					entries = {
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
					},
					x = 18,
					z = 9,
				},
			} :: { any }
		do
			local preview = kit.preview(at.entries)
			local step, survey = stepFor(
				preview,
				{ "drill", "belt", "watch" },
				{ kind = "sell", item = "sunstone_ore", count = 20, by = "belt" }
			)
			expect(step.id).toBe("draw_belt")
			expect(Flow.path(preview, 1, survey)).toBe(nil)
			local stop = Flow.stop(preview, survey)
			expect(`{stop.x},{stop.z}`).toBe(`{at.x},{at.z}`)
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
		expect(Flow.forgeSpot(preview, 1)).toBe(nil)
		expect(stepFor(preview, { "forge" }, TWO_FORGES).id).toBe("place_part")
		-- A line of raw ore is a place for one.
		expect(stepFor(kit.preview(LINE), { "forge" }, TWO_FORGES).id).toBe("place_forge")
	end)

	-- Why it matters: the second gets Sun Bars, which it can't use, and everything behind it stops.
	it("would stop the line there", function()
		-- What the Core gets in a minute, once the line has filled up.
		local function sold(entries: kit.Entries): number
			local world = kit.world(entries)
			for tick = 1, 1_200 do
				world:stepPlot(1)
				if tick == 600 then
					world:drainStats(1)
				end
			end
			return world:drainStats(1).soldValue
		end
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
