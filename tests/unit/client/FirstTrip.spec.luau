--!strict
-- How soon a machine's first item can get to it, which keeps a new machine from saying it needs input too soon.

local harness = require("../../harness")
local kit = require("../build/kit")
local place = require("../../place")

local Content = place.load("src/shared/content/Content")
local FirstTrip = place.load("src/client/factory/FirstTrip")
local Preview = place.load("src/client/build/Preview")

local describe, it, expect = harness.describe, harness.it, harness.expect
local E, S, W = kit.E, kit.S, kit.W

-- A Drill on the node at 4,9 facing east, then six belts east and a Forge: the Forge is at 12,9. With `long`, six more
-- belts turn south after the first six, and the Forge is at 12,15.
local function line(long: boolean?): kit.Entries
	local entries: kit.Entries = { { "drill", 4, 9, E } :: { any } }
	for x = 6, 11 do
		table.insert(entries, { "belt", x, 9, E } :: { any })
	end
	if long then
		for z = 9, 14 do
			table.insert(entries, { "belt", 12, z, S } :: { any })
		end
		table.insert(entries, { "forge", 12, 15, S } :: { any })
	else
		table.insert(entries, { "forge", 12, 9, E } :: { any })
	end
	return entries
end

local function arrivalOf(world: any, x: number, z: number): number?
	local preview = Preview.new(world, 1)
	local forge = preview:at(1, x, z)
	return FirstTrip.arrivals(preview)[forge.id]
end

-- Runs the world until the building at a cell starts working. Returns how many ticks that took.
local function ticksToWork(world: any, x: number, z: number): number
	local id = (Preview.new(world, 1):at(1, x, z) :: any).id
	for ticks = 1, 2000 do
		kit.step(world)
		if world:view(1, id) == "Working" then
			return ticks
		end
	end
	error("it never started")
end

describe("FirstTrip", function()
	it("adds a Drill's time for one ore to a second a belt", function()
		-- A Level 1 Drill digs one in 20 ticks; a Level 1 belt takes 10 ticks a cell.
		expect(arrivalOf(kit.world(line()), 12, 9)).toBe(20 + 6 * 10)
		expect(arrivalOf(kit.world(line(true)), 12, 15)).toBe(20 + 12 * 10)
	end)

	it("is no sooner than the first ore really gets there", function()
		for _, long in { false, true } do
			local world = kit.world(line(long))
			local z = if long then 15 else 9
			local soonest = arrivalOf(world, 12, z) :: number
			local real = ticksToWork(world, 12, z)
			-- The world above has run a tick already.
			expect(real + 1 <= soonest + 2).toBe(true)
			expect(real + 1 >= soonest - 2).toBe(true)
			expect(FirstTrip.quietSeconds(soonest) * 10 > real + 1).toBe(true)
		end
	end)

	it("keeps a short line to the usual ten seconds", function()
		local least = Content.tuning.newMachineQuietSeconds
		expect(FirstTrip.quietSeconds(arrivalOf(kit.world(line()), 12, 9))).toBe(least)
	end)

	it("waits longer on a long line: the trip and a second more", function()
		-- 14 s to get there, and 1 s more.
		expect(FirstTrip.quietSeconds(arrivalOf(kit.world(line(true)), 12, 15))).toBe(15)
	end)

	it("never waits more than a minute", function()
		expect(FirstTrip.quietSeconds(5000)).toBe(Content.tuning.newMachineMostQuietSeconds)
		expect(Content.tuning.newMachineMostQuietSeconds).toBe(60)
	end)

	it("waits the usual ten seconds when nothing feeds it", function()
		local world = kit.world({ { "forge", 12, 9, E } :: { any }, { "belt", 11, 9, E } })
		expect(arrivalOf(world, 12, 9)).toBe(nil)
		expect(FirstTrip.quietSeconds(nil)).toBe(Content.tuning.newMachineQuietSeconds)
	end)

	it("goes by the nearer of two Drills", function()
		local entries = line(true)
		-- A second Drill, on the node at 18,9, joins the long line from the east, ten belts from the Forge.
		table.insert(entries, { "drill", 18, 9, W } :: { any })
		for x = 13, 17 do
			table.insert(entries, { "belt", x, 10, W } :: { any })
		end
		expect(arrivalOf(kit.world(entries), 12, 15)).toBe(20 + 10 * 10)
	end)

	it("doesn't count a paused Drill", function()
		local world = kit.world(line())
		local drill = Preview.new(world, 1):at(1, 4, 9) :: any
		kit.apply(world, { { kind = "Pause", id = drill.id, paused = true } })
		expect(arrivalOf(world, 12, 9)).toBe(nil)
	end)

	it("stays quiet from when it was put down, until its first item could be there", function()
		local quiet = { quietUntil = 0, fed = nil }
		FirstTrip.hold(quiet, 100, 140, 100)
		expect(quiet.quietUntil).toBe(115)
		expect(quiet.fed).toBe(true)
		-- Looking again later changes nothing.
		FirstTrip.hold(quiet, 100, 140, 105)
		expect(quiet.quietUntil).toBe(115)
	end)

	it("stays quiet again from when its line is joined", function()
		-- Put down at 100 with nothing feeding it: the usual ten seconds.
		local quiet = { quietUntil = 0, fed = nil }
		FirstTrip.hold(quiet, 100, nil, 100)
		expect(quiet.quietUntil).toBe(110)
		-- At 108 the last belt joins it to a Drill twelve belts away: 15 s from then.
		FirstTrip.hold(quiet, 100, 140, 108)
		expect(quiet.quietUntil).toBe(123)
		-- A machine that was fed all along isn't held again when its line changes.
		FirstTrip.hold(quiet, nil, 200, 300)
		expect(quiet.quietUntil).toBe(123)
	end)
end)
