--!strict

local BadgeLift = require("../../../src/client/factory/BadgeLift")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- A machine 8 studs across and 6 tall, with a lamp 2 across standing 3 higher at its front.
local BODY = { min = { -4, 0, -4 }, max = { 4, 6, 4 } }
local LAMP = { min = { -1, 6, -3 }, max = { 1, 9, -1 } }
local SHAPE = { BODY, LAMP }
local FOOT = 9.8

local function rise(camera: { number }): number
	return BadgeLift.over({ X = camera[1], Y = camera[2], Z = camera[3] }, SHAPE, FOOT)
end

-- Whether the line from the camera to the badge's foot, over the origin, passes over every box.
local function clears(camera: { number }): boolean
	local foot = FOOT + rise(camera)
	for step = 0, 200 do
		local t = step / 200
		local x, y, z = camera[1] * (1 - t), camera[2] + (foot - camera[2]) * t, camera[3] * (1 - t)
		for _, box in SHAPE do
			local inside = x > box.min[1] and x < box.max[1] and z > box.min[3] and z < box.max[3]
			if inside and y < box.max[2] then
				return false
			end
		end
	end
	return true
end

it("stays put for a camera above the machine", function()
	expect(rise({ 0, 30, -30 })).toBe(0)
	expect(rise({ 20, 12, 5 })).toBe(0)
end)

it("rises for a low camera in front, so the lamp doesn't hide it", function()
	local camera = { 0, 4, -20 }
	expect(rise(camera) > 0).toBe(true)
	expect(clears(camera)).toBe(true)
end)

it("clears the machine from every way round and every height a camera can be", function()
	for turn = 0, 15 do
		local angle = turn * math.pi / 8
		for _, far in { 10, 16, 30, 60 } do
			for _, height in { 0.5, 3, 5, 8, 10 } do
				local camera = { math.sin(angle) * far, height, -math.cos(angle) * far }
				if rise(camera) < BadgeLift.MOST then
					expect(clears(camera)).toBe(true)
				end
			end
		end
	end
end)

it("rises no more than MOST, right up against the machine", function()
	expect(rise({ 0, 1, -4.5 })).toBe(BadgeLift.MOST)
	expect(rise({ 0, 1, 0 })).toBe(BadgeLift.MOST)
end)

it("tells how high a machine stands over a square of floor", function()
	expect(BadgeLift.topOver(SHAPE, 0, -2, 2)).toBe(9)
	expect(BadgeLift.topOver(SHAPE, 2, 2, 1.5)).toBe(6)
	expect(BadgeLift.topOver(SHAPE, 8, 0, 2)).toBe(nil)
end)

describe("topOn", function()
	local HitShapes = require("../../../src/shared/content/HitShapes")
	local FLOOR, CELL = 48, 4

	-- A Lift's models as BuildingModel puts them together, seen from the cell on the floor `over` studs over its
	-- origin: going up, the base, a tube up through the floor and the top on the floor above.
	local function liftUp(over: number): { BadgeLift.Standing }
		local models = { { boxes = HitShapes.lift_base, x = 0, z = 0, base = -over } }
		for y = CELL, FLOOR - 2 * CELL, CELL do
			table.insert(models, { boxes = HitShapes.lift_segment, x = 0, z = 0, base = y - over })
		end
		table.insert(models, { boxes = HitShapes.lift_top, x = 0, z = 0, base = FLOOR - over })
		return models
	end

	local function top(models: { BadgeLift.Standing }): number?
		return BadgeLift.topOn(models, CELL / 2, FLOOR / 2, 16)
	end

	it("is the top of a machine on the cell", function()
		local forge = { { boxes = HitShapes.forge_rollers, x = 0, z = 0, base = 0 } }
		expect(top(forge)).toBe(8.62)
	end)

	it("adds a Level's hardware, which stands on the same origin", function()
		local forge = {
			{ boxes = HitShapes.forge_rollers, x = 0, z = 0, base = 0 },
			{ boxes = HitShapes.forge_level_3, x = 0, z = 0, base = 0 },
		}
		expect((top(forge) :: number) > 8.62).toBe(true)
	end)

	it("has nothing to stand a mark on over a Lift's tube going up to the ceiling", function()
		expect(top(liftUp(0))).toBe(nil)
	end)

	it("stands a mark on a Lift's top, on the floor above", function()
		local over = top(liftUp(FLOOR)) :: number
		expect(over ~= nil and over < 4).toBe(true)
	end)

	it("counts nothing on another floor", function()
		expect(top({ { boxes = HitShapes.forge_rollers, x = 0, z = 0, base = -FLOOR } })).toBe(nil)
		expect(top({ { boxes = HitShapes.forge_rollers, x = 0, z = 0, base = FLOOR } })).toBe(nil)
	end)
end)
