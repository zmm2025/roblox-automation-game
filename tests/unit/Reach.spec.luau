--!strict

local Content = require("../../src/shared/content/Content")
local Reach = require("../../src/shared/Reach")
local WorldConfig = require("../../src/shared/WorldConfig")
local harness = require("../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local RECT = { x = 10, z = 4, width = 2, depth = 2 }

-- A position on a plot, in cells from a floor's corner, with a height in studs.
local function at(plotIndex: number, floor: number, x: number, z: number, height: number): any
	local base = -(floor - 1) * WorldConfig.FLOOR_HEIGHT
	local worldX, worldY, worldZ = WorldConfig.plotToWorldXYZ(plotIndex, x * 4, base + height, z * 4)
	return { X = worldX, Y = worldY, Z = worldZ }
end

describe("Reach", function()
	it("measures from the edge of things, on every plot and floor", function()
		for plotIndex = 1, WorldConfig.PLOT_COUNT do
			for floor = 1, 3 do
				local function from(x: number, z: number, height: number): number
					return Reach.toRect(plotIndex, floor, RECT, at(plotIndex, floor, x, z, height))
				end
				expect(from(11, 5, 3)).toBeCloseTo(0)
				expect(from(8, 5, 3)).toBeCloseTo(8)
				expect(from(14, 5, 3)).toBeCloseTo(8)
				expect(from(11, 8, 3)).toBeCloseTo(8)
				expect(from(8.5, 3, 3)).toBeCloseTo(math.sqrt(36 + 16))
				expect(from(11, 5, Reach.HEIGHT + 5)).toBeCloseTo(5)
				expect(from(11, 5, 3 - WorldConfig.FLOOR_HEIGHT)).toBeCloseTo(45)
			end
		end
	end)

	it("measures to nodes", function()
		local node = Content.floors[1].nodes[1]
		expect(Reach.toNode(2, 1, node, at(2, 1, node.x - 1, node.z + 1, 3))).toBeCloseTo(4)
	end)

	it("finds the nearest node within reach", function()
		for index, node in Content.floors[1].nodes do
			expect(Reach.nearestNode(3, 1, at(3, 1, node.x + 1, node.z - 1, 3), 10)).toBe(index)
		end
		expect(Reach.nearestNode(3, 1, at(3, 1, -20, -20, 3), 10)).toBe(nil)
	end)

	it("finds the node a ray meets", function()
		for plotIndex = 1, WorldConfig.PLOT_COUNT do
			for index, node in Content.floors[2].nodes do
				local above = at(plotIndex, 2, node.x + 1, node.z + 1, 30)
				local middle = at(plotIndex, 2, node.x + 1, node.z + 1, 2)
				expect(Reach.nodeAlong(plotIndex, 2, above, middle)).toBe(index)
				-- The other way, it's behind.
				expect(Reach.nodeAlong(plotIndex, 2, middle, above)).toBe(index)
				expect(Reach.nodeAlong(plotIndex, 2, above, at(plotIndex, 2, node.x + 1, node.z + 1, 40))).toBe(nil)
			end
		end
		local from = at(1, 1, -5, -5, 30)
		expect(Reach.nodeAlong(1, 1, from, at(1, 1, -5, -5, 0))).toBe(nil)
	end)
end)
