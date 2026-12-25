--!strict

local HitShapes = require("../../../src/shared/content/HitShapes")
local Lens = require("../../../src/client/camera/Lens")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("Lens", function()
	local drill = assert(Lens.hull(HitShapes.drill_rollers))

	it("counts the room between a Drill's legs as inside it", function()
		-- Beside the shaft, under the body: in none of the Drill's own boxes.
		expect(Lens.distance(drill, 3, 5, 1)).toBe(0)
		expect(Lens.step("none", Lens.distance(drill, 3, 5, 1), "no")).toBe("gone")
	end)

	it("measures from the nearest face", function()
		expect(Lens.distance(drill, 0, drill.max[2] + 2, 0)).toBe(2)
		expect(Lens.distance(drill, drill.max[1] + 3, 1, drill.max[3] + 4)).toBe(5)
	end)

	it("has no hull for a model with no boxes", function()
		expect(Lens.hull({})).toBe(nil)
	end)

	it("leaves a machine beside the camera alone", function()
		expect(Lens.step("none", Lens.ENTER + 0.1, "no")).toBe("none")
	end)

	it("keeps a machine that a player stands against in first person", function()
		expect(Lens.step("none", 1, "no")).toBe("none")
		expect(Lens.step("gone", 1, "no")).toBe("none")
	end)

	it("only makes a ghost of one the line to the player runs along", function()
		expect(Lens.step("none", 1, "beside")).toBe("ghost")
	end)

	it("only makes a ghost of one further off between the camera and the player", function()
		expect(Lens.step("none", Lens.FILL_ENTER + 1, "across")).toBe("ghost")
		expect(Lens.step("none", Lens.FILL_ENTER - 1, "across")).toBe("gone")
		expect(Lens.step("gone", 20, "across")).toBe("ghost")
		expect(Lens.step("ghost", 20, "no")).toBe("none")
	end)

	it("doesn't flicker for a camera resting at either edge", function()
		for _, between: Lens.Between in { "no" :: Lens.Between, "across" } do
			local edge = if between == "across" then Lens.FILL_ENTER else Lens.ENTER
			local fade: Lens.Fade = "none"
			local changes = 0
			for step = 1, 200 do
				local now: Lens.Fade = Lens.step(fade, edge + 0.2 * math.sin(step), between)
				if now ~= fade and step > 10 then
					changes += 1
				end
				fade = now
			end
			expect(changes).toBe(0)
			expect(fade).toBe("gone")
		end
	end)

	it("tells a top-down view with the same slack", function()
		expect(Lens.isTopDown(false, 0.5)).toBe(false)
		expect(Lens.isTopDown(true, 0.5)).toBe(true)
		expect(Lens.isTopDown(false, 0.8)).toBe(true)
		expect(Lens.isTopDown(true, 0.3)).toBe(false)
	end)
end)

describe("Lens.crosses", function()
	local box = { min = { -2, 0, -2 }, max = { 2, 6, 2 } }

	it("says whether a line goes through a box or ends in it", function()
		expect(Lens.crosses(box, { 0, 3, 20 }, { 0, 3, -20 })).toBe(true)
		expect(Lens.crosses(box, { 0, 3, 20 }, { 0, 3, 0 })).toBe(true)
		expect(Lens.crosses(box, { 0, 3, 20 }, { 0, 3, 5 })).toBe(false)
		expect(Lens.crosses(box, { 2.1, 3, 20 }, { 2.1, 3, -20 })).toBe(false)
		expect(Lens.crosses(box, { 0, 20, 20 }, { 0, 5, -20 })).toBe(false)
	end)
end)

describe("Lens.fills", function()
	-- The corners of a box 8 across and 8 high, 8 deep, in the order of Lens.fills.
	local function corners(x: number, away: number): { Lens.Point }
		local list = {}
		for corner = 0, 7 do
			table.insert(list, {
				x + (if corner % 2 == 0 then -4 else 4),
				if corner // 2 % 2 == 0 then -4 else 4,
				away + (if corner // 4 == 0 then -4 else 4),
			})
		end
		return list
	end

	it("is the share of the screen that a box takes up", function()
		-- Its front is 10 off, where the view is 20 by 20.
		expect(Lens.fills(corners(0, 14), 100, 1, 1)).toBeCloseTo(0.16, 1e-9)
		expect(Lens.fills(corners(0, 2), 100, 1, 1)).toBe(1)
		expect(Lens.fills(corners(60, 14), 100, 1, 1)).toBe(0)
	end)

	it("only counts what is in front of the player", function()
		expect(Lens.fills(corners(0, 14), 9, 1, 1)).toBe(0)
		expect(Lens.fills(corners(0, -20), 9, 1, 1)).toBe(0)
		-- The camera is in the box, and the player at its back.
		expect(Lens.fills(corners(0, 0), 3, 1, 1)).toBe(1)
	end)
end)

describe("Lens.view", function()
	local function way(hides: number, fills: number): Lens.Way
		return { hides = hides, fills = fills }
	end

	it("leaves a machine solid that hides little of the player and isn't big", function()
		expect(Lens.view("none", 20, way(0.2, 0.1), false)).toBe("none")
		expect(Lens.view("none", 2, way(0.2, 0.1), false)).toBe("none")
	end)

	it("fades one that hides a good part of them, further from close by", function()
		expect(Lens.view("none", 20, way(0.5, 0), false)).toBe("ghost")
		expect(Lens.view("none", 5, way(0.5, 0), false)).toBe("trace")
	end)

	it("fades one that fills the view to a trace, whether it hides them or not", function()
		expect(Lens.view("none", 7, way(0, 0.4), false)).toBe("trace")
	end)

	it("doesn't flicker at an edge", function()
		expect(Lens.view("ghost", 20, way(0.2, 0), false)).toBe("ghost")
		expect(Lens.view("ghost", 20, way(0.1, 0), false)).toBe("none")
		expect(Lens.view("trace", 9, way(0, 0.25), false)).toBe("trace")
		expect(Lens.view("trace", 9, way(0, 0.15), false)).toBe("none")
	end)

	it("keeps one that was just put down solid, but not with the camera in it", function()
		expect(Lens.view("none", 5, way(0.9, 0.9), true)).toBe("none")
		expect(Lens.view("none", 20, way(1, 0), true)).toBe("ghost")
		expect(Lens.view("none", 0, way(0, 1), true)).toBe("gone")
	end)
end)
