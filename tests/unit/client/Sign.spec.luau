--!strict

local Sign = require("../../../src/client/guide/Sign")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- What the camera's field of view is in the game.
local VIEW = 70

describe("the guide's arrow", function()
	it("is whole where a new player stands from the first Forge's place", function()
		expect(Sign.arrow(14, VIEW)).toBe(1)
		expect(Sign.arrow(16, VIEW)).toBe(1)
	end)

	it("is gone before it fills the middle of the screen", function()
		expect(Sign.arrow(7, VIEW)).toBe(0)
		expect(Sign.share(7, VIEW) < 0.5).toBe(true)
	end)

	it("goes by how much of the screen it takes, whatever the view", function()
		-- Zoomed in by half the view, it is as big from twice as far, more or less.
		expect(Sign.arrow(14, 35)).toBe(0)
		expect(Sign.arrow(30, 35)).toBe(1)
	end)
end)

describe("the glow", function()
	it("comes when little of the arrow shows, and stays until most of it does", function()
		expect(Sign.glows(false, 1, true, false)).toBe(false)
		expect(Sign.glows(false, 0.6, true, false)).toBe(false)
		expect(Sign.glows(false, 0.4, true, false)).toBe(true)
		expect(Sign.glows(true, 0.6, true, false)).toBe(true)
		expect(Sign.glows(true, 0.8, true, false)).toBe(false)
	end)

	it("comes when the arrow is off the screen, or something is in front of the thing", function()
		expect(Sign.glows(false, 1, false, false)).toBe(true)
		expect(Sign.glows(false, 1, true, true)).toBe(true)
	end)

	it("leaves a sign at every distance", function()
		for studs = 1, 60 do
			local seen = Sign.arrow(studs, VIEW)
			for _, was in { false, true } do
				expect(seen >= 0.5 or Sign.glows(was, seen, true, false)).toBe(true)
			end
		end
	end)
end)
