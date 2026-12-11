--!strict

local Version = require("../../src/shared/sim/Version")
local harness = require("../harness")

local it, expect = harness.it, harness.expect

it("is a positive whole number", function()
	expect(type(Version)).toBe("number")
	expect(Version > 0 and Version % 1 == 0).toBe(true)
end)
