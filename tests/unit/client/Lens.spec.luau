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
