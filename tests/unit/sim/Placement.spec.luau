--!strict

local Placement = require("../../../src/shared/sim/Placement")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local N, E, S = simkit.N, simkit.E, simkit.S
local put = simkit.put

local NODES = { { x = 11, z = 17, item = "ore" } }

describe("canPlace", function()
	local content = simkit.content(NODES, 3)
	local world = simkit.world(content, { put("belt", 5, 5, N), put("belt", 8, 8, N, { floor = 2 }) })
	local view = world:placement(1)

	local function check(reason: string, typeId: any, floor: any, x: any, z: any, rot: any, config: number?)
		local ok, got = Placement.canPlace(view, typeId, floor, x, z, rot, config)
		expect(got).toBe(reason)
		expect(ok).toBe(reason == "Ok")
	end

	it("allows free cells", function()
		check("Ok", "belt", 1, 0, 0, N)
		check("Ok", "belt", 3, 23, 23, S)
		check("Ok", "assembler", 1, 21, 0, E)
		check("Ok", "forge", 1, 3, 5, E)
	end)

	it("refuses what isn't a building or a rotation", function()
		check("UnknownType", "nonsense", 1, 0, 0, N)
		check("UnknownType", nil, 1, 0, 0, N)
		check("UnknownType", "core", 1, 0, 0, N)
		check("BadRotation", "belt", 1, 0, 0, 4)
		check("BadRotation", "belt", 1, 0, 0, 0.5)
		check("BadRotation", "belt", 1, 0, 0, "0")
	end)

	it("refuses floors that aren't unlocked", function()
		check("FloorLocked", "belt", 0, 0, 0, N)
		check("FloorLocked", "belt", 4, 0, 0, N)
		check("FloorLocked", "belt", 1.5, 0, 0, N)
	end)

	it("refuses cells off the grid", function()
		check("OutOfBounds", "belt", 1, -1, 0, N)
		check("OutOfBounds", "belt", 1, 24, 0, N)
		check("OutOfBounds", "forge", 1, 23, 0, N)
		check("OutOfBounds", "assembler", 1, 0, 22, N)
		check("OutOfBounds", "belt", 1, 0.5, 0, N)
		check("OutOfBounds", "belt", 1, 0, 0 / 0, N)
	end)

	it("refuses the lift pad", function()
		check("Blocked", "belt", 1, 0, 22, N)
		check("Blocked", "forge", 2, 1, 21, N)
	end)

	it("refuses cells that are taken", function()
		check("Occupied", "belt", 1, 5, 5, E)
		check("Occupied", "forge", 1, 4, 4, N)
		check("Occupied", "belt", 1, 10, 22, N)
		check("Occupied", "belt", 2, 13, 23, N)
		check("Ok", "belt", 2, 5, 5, N)
	end)

	it("only allows drills on nodes, and only drills", function()
		check("Ok", "drill", 1, 11, 17, S)
		check("NotOnNode", "drill", 1, 12, 17, S)
		check("NotOnNode", "drill", 1, 2, 2, S)
		check("NotOnNode", "drill", 2, 11, 17, S)
		check("OnNode", "belt", 1, 11, 17, S)
		check("OnNode", "forge", 1, 12, 18, S)
		check("Occupied", "drill", 1, 5, 5, S)
	end)

	it("needs both of a lift's cells", function()
		check("Ok", "lift", 1, 3, 3, N, 0)
		check("FloorLocked", "lift", 1, 3, 3, N, 1)
		check("FloorLocked", "lift", 3, 3, 3, N, 0)
		check("Ok", "lift", 3, 3, 3, N, 1)
		check("Occupied", "lift", 1, 8, 8, N, 0)
		check("OnNode", "lift", 2, 11, 17, N, 1)
	end)

	it("can look through a building that is moving", function()
		local id = simkit.id(world, 5, 5)
		local ok = Placement.canPlace(view, "belt", 1, 5, 5, E, 0, id)
		expect(ok).toBe(true)
	end)
end)

describe("output", function()
	it("follows the building's rotation", function()
		local def = simkit.world(simkit.content(), {}).catalog.byId.forge
		local spots = {}
		for rot = 0, 3 do
			local x, z = Placement.output(def, 10, 10, rot)
			table.insert(spots, `{x},{z}`)
		end
		expect(spots).toEqual({ "10,10", "11,10", "11,11", "10,11" })
	end)

	it("is nil for a building without one", function()
		local def = simkit.world(simkit.content(), {}).catalog.byId.portal
		local x = Placement.output(def, 10, 10, 0)
		expect(x).toBe(nil)
	end)
end)
