--!strict

local StandIns = require("../../../src/shared/rules/StandIns")
local Types = require("../../../src/shared/sim/Types")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local N, E, S, W = simkit.N, simkit.E, simkit.S, simkit.W
local put = simkit.put

-- The ways through a building among some others, each as a list of cells with the way they go.
local function ways(entry: Types.LayoutBuilding, others: { Types.LayoutBuilding }): { { string } }
	local cells: { [string]: Types.LayoutBuilding } = {}
	for _, other in others do
		cells[`{other.x} {other.z}`] = other
	end
	local list = {}
	for _, belts in
		StandIns.of(entry, function(x, z)
			return cells[`{x} {z}`]
		end)
	do
		local way = {}
		for _, belt in belts do
			table.insert(way, `{belt.x} {belt.z} {({ "N", "E", "S", "W" })[belt.rot + 1]}`)
		end
		table.insert(list, way)
	end
	return list
end

describe("of", function()
	it("goes from the way in to the way out", function()
		local forge = put("forge", 6, 4, S)
		expect(ways(forge, { put("belt", 6, 3, S), put("belt", 6, 6, S) })).toEqual({ { "6 4 S", "6 5 S" } })
		-- Round the corner to a way out on the other side.
		expect(ways(forge, { put("belt", 7, 3, S), put("belt", 6, 6, S) })).toEqual({ { "7 4 W", "6 4 S", "6 5 S" } })
	end)

	it("joins several ways in, and then tries each alone", function()
		local forge = put("forge", 6, 4, S)
		expect(ways(forge, { put("belt", 6, 3, S), put("belt", 8, 5, W), put("belt", 6, 6, S) })).toEqual({
			{ "6 4 S", "6 5 S", "7 5 W" },
			{ "6 4 S", "6 5 S" },
			{ "7 5 W", "6 5 S" },
		})
	end)

	it("goes nowhere without both a way in and something ahead to take what comes out", function()
		local forge = put("forge", 6, 4, S)
		expect(ways(forge, { put("belt", 6, 3, S) })).toEqual({})
		expect(ways(forge, { put("belt", 6, 6, S) })).toEqual({})
		-- That Belt comes back at it, and this one goes past.
		expect(ways(forge, { put("belt", 6, 3, S), put("belt", 6, 6, N) })).toEqual({})
		expect(ways(forge, { put("belt", 6, 3, E), put("belt", 6, 6, S) })).toEqual({})
	end)

	it("lets a lift be fed only from behind", function()
		local lift = put("lift", 6, 5, E, { config = 0 })
		local ahead = put("belt", 7, 5, E)
		expect(ways(lift, { put("belt", 5, 5, E), ahead })).toEqual({ { "6 5 E" } })
		expect(ways(lift, { put("belt", 6, 4, S), ahead })).toEqual({})
	end)
end)
