--!strict

local Content = require("../../../src/shared/content/Content")
local Flow = require("../../../src/shared/rules/Flow")
local Sim = require("../../../src/shared/sim/Sim")
local Types = require("../../../src/shared/sim/Types")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local S, W = simkit.S, simkit.W
local put, run, join = simkit.put, simkit.run, simkit.join

local MINUTE = 600

local function plot(layout: { Types.LayoutBuilding }): Sim.World
	local world = Sim.new(Content)
	world:addPlot(1, 1)
	world:apply(1, { kind = "LoadLayout", buildings = layout })
	world:step()
	return world
end

-- What a layout earns in a minute, by the estimate and as it plays out.
local function both(layout: { Types.LayoutBuilding }): (number, number)
	local world = plot(layout)
	local guess = Flow.new(world:placement(1)):solve() * MINUTE
	for _ = 1, 2 * MINUTE do
		world:step()
	end
	world:drainStats(1)
	for _ = 1, 4 * MINUTE do
		world:step()
	end
	return guess, world:drainStats(1).soldValue / 4
end

local function expectClose(layout: { Types.LayoutBuilding })
	local guess, played = both(layout)
	expect(played > 0).toBe(true)
	expect(guess).toBeCloseTo(played, played * 0.05)
end

-- A Drill whose ore goes down a line of belts to the Core, with a place for a Forge on the way.
local DRILL = put("drill", 11, 17, S)
local LINE = run(11, 19, S, 3)

describe("solve", function()
	it("finds what a Drill sells", function()
		expectClose(join({ DRILL }, LINE))
		expectClose(join({ put("drill", 11, 17, S, { tier = 3 }) }, LINE))
	end)

	it("counts what a Forge makes of it", function()
		expectClose(join({ DRILL, put("forge", 11, 19, S) }, run(11, 21, S, 1)))
	end)

	it("lets a line that ends nowhere earn nothing", function()
		local guess = both(join({ DRILL }, run(11, 19, S, 1)))
		expect(guess).toBe(0)
	end)
end)

describe("changes", function()
	-- Two lines that have nothing to do with each other.
	local other = Content.floors[1].nodes[2]

	it("says what a change does to the line it is on, and to no other", function()
		local world = plot(join({ DRILL, put("drill", other.x, other.z, S) }, LINE))
		local flow = Flow.new(world:placement(1))
		flow:solve()
		local mark = flow:mark()
		local drill = (world:buildingAt(1, 1, DRILL.x, DRILL.z) :: any).id
		flow:setTier(drill, 2)
		local now = flow:solve()
		local changes = flow:changes(mark)
		local change = changes[Flow.spot(1, DRILL.x, DRILL.z)]
		expect(change.now > change.was).toBe(true)
		expect(change.now).toBeCloseTo(now, 1e-6)
		expect(change.gotStuck).toBe(false)
		expect(changes[Flow.spot(1, other.x, other.z)]).toBe(nil)

		flow:back(mark)
		flow:setTier(drill, 1)
		flow:solve()
		expect((next(flow:changes(mark)))).toBe(nil)
	end)

	it("notices a Drill that stops", function()
		local world = plot(join({ DRILL }, LINE))
		local flow = Flow.new(world:placement(1))
		flow:solve()
		local mark = flow:mark()
		flow:remove((world:buildingAt(1, 1, 11, 20) :: any).id)
		expect(flow:solve()).toBe(0)
		expect(flow:changes(mark)[Flow.spot(1, DRILL.x, DRILL.z)].gotStuck).toBe(true)
	end)
end)

describe("belts", function()
	it("says which back up, and which carry something", function()
		local layout = join({ DRILL }, LINE, run(20, 5, W, 2))
		local world = plot(layout)
		local flow = Flow.new(world:placement(1))
		flow:solve()
		local function id(x: number, z: number): number
			return (world:buildingAt(1, 1, x, z) :: any).id
		end
		expect(flow:carries({ id(11, 20) })).toBe(true)
		expect(flow:backsUp({ id(11, 20) })).toBe(false)
		expect(flow:carries({ id(20, 5) })).toBe(false)
		flow:remove(id(11, 21))
		flow:solve()
		expect(flow:backsUp({ id(11, 20) })).toBe(true)
	end)
end)
