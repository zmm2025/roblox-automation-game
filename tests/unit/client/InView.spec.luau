--!strict

local InView = require("../../../src/client/world/InView")
local harness = require("../../harness")

local it, expect = harness.it, harness.expect

-- A 70 degree half-angle, about a wide screen's corner with a margin.
local CONE = math.cos(math.rad(70))

local function at(degrees: number, studs: number): (number, number)
	return math.cos(math.rad(degrees)) * studs, studs
end

it("sees what is in front of the camera", function()
	local along, studs = at(0, 100)
	expect(InView.could(along, studs, 1, CONE)).toBe(true)
	along, studs = at(69, 100)
	expect(InView.could(along, studs, 1, CONE)).toBe(true)
end)

it("does not see a small thing behind the camera or well off to the side", function()
	local along, studs = at(180, 100)
	expect(InView.could(along, studs, 1, CONE)).toBe(false)
	along, studs = at(90, 100)
	expect(InView.could(along, studs, 1, CONE)).toBe(false)
end)

it("sees a big thing whose middle is off the screen but whose edge is on it", function()
	-- 30 degrees past the edge, but 60 studs across at 100 studs away reaches back in.
	local along, studs = at(100, 100)
	expect(InView.could(along, studs, 60, CONE)).toBe(true)
	expect(InView.could(along, studs, 20, CONE)).toBe(false)
end)

it("sees anything the camera is inside", function()
	local along, studs = at(180, 5)
	expect(InView.could(along, studs, 6, CONE)).toBe(true)
end)
