--!strict

local CrackPaths = require("../../src/shared/CrackPaths")
local harness = require("../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- One line of numbers for a set of cracks, to compare them.
local function shapeOf(cracks: { CrackPaths.Crack }): string
	local parts = {}
	for _, crack in cracks do
		for _, line in crack.lines do
			for _, point in line do
				table.insert(parts, string.format("%.3f,%.3f", point.x, point.y))
			end
			table.insert(parts, "|")
		end
	end
	return table.concat(parts, " ")
end

describe("CrackPaths", function()
	it("makes as many cracks as asked", function()
		for count = 1, 8 do
			expect(#CrackPaths.make(7, count)).toBe(count)
		end
	end)

	it("is the same every time for the same seed", function()
		expect(shapeOf(CrackPaths.make(42, 6))).toBe(shapeOf(CrackPaths.make(42, 6)))
	end)

	it("is different for each plot and layer", function()
		-- Seeds as the seals over unopened floors make them: plot * 100 + layer.
		local seen: { [string]: boolean } = {}
		for plot = 1, 6 do
			for layer = 1, 6 do
				local shape = shapeOf(CrackPaths.make(plot * 100 + layer, 5, 0.15, 3))
				expect(seen[shape]).toBe(nil)
				seen[shape] = true
			end
		end
	end)

	it("runs out from the middle and stays within reach", function()
		for seed = 1, 50 do
			for _, crack in CrackPaths.make(seed, 6) do
				local main = crack.lines[1]
				local lastRadius = -1
				for _, point in main do
					local radius = math.sqrt(point.x * point.x + point.y * point.y)
					expect(radius > lastRadius).toBe(true)
					expect(radius <= 1.0001).toBe(true)
					lastRadius = radius
				end
				for index = 2, #crack.lines do
					for _, point in crack.lines[index] do
						expect(math.sqrt(point.x * point.x + point.y * point.y) <= 1.5).toBe(true)
					end
				end
			end
		end
	end)

	it("forks some cracks and not others", function()
		local forked, plain = 0, 0
		for seed = 1, 40 do
			for _, crack in CrackPaths.make(seed, 6) do
				if #crack.lines > 1 then
					forked += 1
				else
					plain += 1
				end
			end
		end
		expect(forked > 0).toBe(true)
		expect(plain > 0).toBe(true)
	end)

	it("spreads the cracks round the middle", function()
		local cracks = CrackPaths.make(3, 4)
		-- Each crack's end points a different quarter of the way round, give or take.
		local quarters: { [number]: boolean } = {}
		for _, crack in cracks do
			local last = crack.lines[1][#crack.lines[1]]
			local angle = math.atan2(last.y, last.x) % (2 * math.pi)
			quarters[math.floor(angle / (math.pi / 2))] = true
		end
		local count = 0
		for _ in quarters do
			count += 1
		end
		expect(count >= 3).toBe(true)
	end)

	it("follows the top of a Geode rock", function()
		expect(CrackPaths.geodeTop(0)).toBeCloseTo(0.72)
		expect(CrackPaths.geodeTop(2.63)).toBeCloseTo(1.07)
		-- Between two rings it is a straight line.
		expect(CrackPaths.geodeTop((2.63 + 3.68) / 2)).toBeCloseTo((1.07 + 0.85) / 2)
		expect(CrackPaths.geodeTop(5)).toBe(0)
	end)
end)
