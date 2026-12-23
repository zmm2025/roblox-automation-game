--!strict

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local GridRay = require("../../../src/client/factory/GridRay")
local HitShapes = require("../../../src/shared/content/HitShapes")
local Visuals = require("../../../src/shared/content/Visuals")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function point(v: { number }): any
	return { X = v[1], Y = v[2], Z = v[3] }
end

local function cast(boxes: { GridRay.Box }, from: { number }, along: { number }): number?
	return GridRay.shape(point(from), point(along), boxes)
end

-- Every model a building is drawn from.
local function buildingModels(): { string }
	local names = {}
	for _, art in Visuals.buildings :: { [string]: any } do
		for _, key in { "model", "left", "right", "segment", "top" } do
			if art[key] then
				table.insert(names, art[key])
			end
		end
		for _, name in art.hardware or {} do
			table.insert(names, name)
		end
	end
	return names
end

-- How far a model's parts reach, from its generated model file: { min, max }.
local function boundsOf(name: string): ({ number }, { number })
	local model = serde.decode("json", fs.readFile(`assets/models/{name}.model.json`)) :: any
	local min, max = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for _, part in model.children do
		local at, size = part.properties.CFrame, part.properties.Size
		for axis = 1, 3 do
			min[axis] = math.min(min[axis], at[axis] - size[axis] / 2)
			max[axis] = math.max(max[axis], at[axis] + size[axis] / 2)
		end
	end
	return min, max
end

describe("shape", function()
	local boxes = {
		{ min = { 0, 0, 0 }, max = { 2, 2, 2 } },
		{ min = { 0, 4, 0 }, max = { 2, 6, 2 } },
	}

	it("meets the nearest of its boxes", function()
		expect(cast(boxes, { 1, 10, 1 }, { 0, -1, 0 })).toBe(4)
		expect(cast(boxes, { 1, -10, 1 }, { 0, 1, 0 })).toBe(10)
		expect(cast(boxes, { -3, 1, 1 }, { 1, 0, 0 })).toBe(3)
	end)

	it("misses through the gap between them, and beside them", function()
		expect(cast(boxes, { -3, 3, 1 }, { 1, 0, 0 })).toBe(nil)
		expect(cast(boxes, { 3, 10, 1 }, { 0, -1, 0 })).toBe(nil)
		expect(cast(boxes, { 1, 10, 1 }, { 0, 1, 0 })).toBe(nil)
	end)

	it("meets it at once from inside", function()
		expect(cast(boxes, { 1, 1, 1 }, { 1, 0, 0 })).toBe(0)
	end)

	it("misses with no boxes", function()
		expect(cast({}, { 1, 1, 1 }, { 1, 0, 0 })).toBe(nil)
	end)
end)

describe("hit shapes", function()
	it("has a few boxes for every model a building is drawn from", function()
		for _, name in buildingModels() do
			local boxes = HitShapes[name]
			expect(boxes ~= nil).toBe(true)
			expect(#boxes >= 1 and #boxes <= 5).toBe(true)
		end
	end)

	it("keeps each model's boxes inside its parts, and reaching as far as they do", function()
		for name, boxes in HitShapes do
			local min, max = boundsOf(name)
			for axis = 1, 3 do
				local least, most = math.huge, -math.huge
				for _, box in boxes do
					expect(box.min[axis] >= min[axis] - 0.05).toBe(true)
					expect(box.max[axis] <= max[axis] + 0.05).toBe(true)
					expect(box.min[axis] < box.max[axis]).toBe(true)
					least, most = math.min(least, box.min[axis]), math.max(most, box.max[axis])
				end
				expect(math.abs(least - min[axis]) < 0.05).toBe(true)
				expect(math.abs(most - max[axis]) < 0.05).toBe(true)
			end
		end
	end)

	-- Each machine is narrower at the top than its base. A ray from front to back past the side of its top is inside the
	-- box round the whole model, which once stood for it, but misses the model.
	for _, kind in { "drill", "forge", "cracker", "assembler", "generator", "cash_portal" } do
		it(`lets a ray past the top of a {kind} go by`, function()
			local name = (Visuals.buildings :: any)[kind].model
			local min, max = boundsOf(name)
			local x, y = max[1] - 0.3, max[2] * 0.8
			expect(x > min[1] and x < max[1] and y > min[2] and y < max[2]).toBe(true)
			expect(cast(HitShapes[name], { x, y, min[3] - 5 }, { 0, 0, 1 })).toBe(nil)
			-- Lower down, the same ray meets its base.
			expect(cast(HitShapes[name], { x, 1, min[3] - 5 }, { 0, 0, 1 }) ~= nil).toBe(true)
		end)
	end

	it("lets a ray along the groove between a Drill's tray and its body go by", function()
		local boxes = HitShapes.drill_rollers
		expect(cast(boxes, { -10, 1.5, -1.85 }, { 1, 0, 0 })).toBe(nil)
		-- Either side of the groove, it meets the Drill.
		expect(cast(boxes, { -10, 1.5, -2.5 }, { 1, 0, 0 }) ~= nil).toBe(true)
		expect(cast(boxes, { -10, 1.5, -1.2 }, { 1, 0, 0 }) ~= nil).toBe(true)
	end)

	it("lets a ray down past the back corner of a Drill go by, onto the floor", function()
		expect(cast(HitShapes.drill_rollers, { 3.5, 20, 3.5 }, { 0, -1, 0 })).toBe(nil)
	end)
end)
