--!strict
-- Following a line from a building: whether it gets to the Core, and where it stops when it doesn't.

local harness = require("../../harness")
local kit = require("../build/kit")
local place = require("../../place")

local Trace = place.load("src/client/guide/Trace")

local describe, it, expect = harness.describe, harness.it, harness.expect
local N, E, S, W = kit.N, kit.E, kit.S, kit.W

local function follow(entries: kit.Entries, x: number, z: number): (any, any)
	local preview = kit.preview(entries)
	return Trace.follow(preview, preview:at(1, x, z)), preview
end

local function brokenAt(line: any): string?
	local broken = line.broken
	return if broken then `{broken.kind} {broken.x},{broken.z}` else nil
end

describe("Trace.follow", function()
	it("gets from a drill to the Core along a belt", function()
		local line = follow(
			{ { "drill", 11, 17, S }, { "belt", 11, 19, S }, { "belt", 11, 20, S }, { "belt", 11, 21, S } },
			11,
			17
		)
		expect(line.sold).toBe(true)
		expect(line.taken).toBe(true)
		expect(#line.path).toBe(4)
		expect(line.path[4].typeId).toBe("core")
		-- The other front cell of the drill has nothing on it, but the line still sells.
		expect(line.broken).toBe(nil)
	end)

	it("says a drill with nothing in front of it needs a belt there", function()
		local line = follow({ { "drill", 11, 17, E } }, 11, 17)
		expect(line.sold).toBe(false)
		expect(line.taken).toBe(false)
		expect(line.path).toBe(nil)
		expect(brokenAt(line)).toBe("needsBelt 13,17")
	end)

	it("finds the gap in a belt", function()
		local line =
			follow({ { "drill", 4, 9, E }, { "belt", 6, 9, E }, { "belt", 7, 9, E }, { "belt", 9, 9, E } }, 4, 9)
		expect(line.sold).toBe(false)
		expect(line.taken).toBe(true)
		-- Not the drill's other front cell, as the first one takes what it makes.
		expect(brokenAt(line)).toBe("beltEnds 8,9")
	end)

	-- At 39:43 and 40:22 in the second playtest, "Belt ends here" stood on the empty ends of a bridge's other lane, with
	-- nothing on it, while its loaded lane went on to the Core.
	it("only follows the lane of a bridge that its items go over on", function()
		for _, rot in { S, E, W } do
			local line = follow({
				{ "drill", 11, 17, S },
				{ "belt", 11, 19, S },
				{ "belt", 11, 20, S },
				{ "bridge", 11, 21, rot },
			}, 11, 17)
			expect(line.sold).toBe(true)
			expect(line.broken).toBe(nil)
		end
		-- On the bridge's crossing lane instead, with its main lane empty.
		local line = follow({
			{ "drill", 4, 9, E },
			{ "belt", 6, 9, E },
			{ "bridge", 7, 9, N },
			{ "belt", 8, 9, E },
		}, 4, 9)
		expect(brokenAt(line)).toBe("beltEnds 9,9")
	end)

	it("finds a belt that faces the wrong way", function()
		local line = follow({ { "drill", 11, 17, E }, { "belt", 13, 17, W } }, 11, 17)
		expect(line.taken).toBe(false)
		expect(brokenAt(line)).toBe("wrongWay 13,17")
		local turned = follow({ { "drill", 11, 17, E }, { "belt", 13, 17, E }, { "belt", 14, 17, W } }, 11, 17)
		expect(brokenAt(turned)).toBe("wrongWay 14,17")
	end)

	it("stops at a belt that runs off the floor", function()
		local line = follow({ { "belt", 23, 4, E } }, 23, 4)
		expect(brokenAt(line)).toBe("beltEnds 23,4")
	end)

	it("goes on through a machine", function()
		local entries: kit.Entries = {
			{ "drill", 11, 17, N },
			{ "belt", 11, 16, N },
			{ "forge", 11, 14, N },
		}
		local line = follow(entries, 11, 17)
		expect(line.sold).toBe(false)
		expect(brokenAt(line)).toBe("needsBelt 11,13")
	end)

	it("never ends on a loop", function()
		local line =
			follow({ { "belt", 3, 3, E }, { "belt", 4, 3, S }, { "belt", 4, 4, W }, { "belt", 3, 4, N } }, 3, 3)
		expect(line.sold).toBe(false)
		expect(line.broken).toBe(nil)
	end)

	it("lists the middles of the buildings along the way", function()
		local entries: kit.Entries =
			{ { "drill", 11, 17, S }, { "belt", 11, 19, S }, { "belt", 11, 20, S }, { "belt", 11, 21, S } }
		local line, preview = follow(entries, 11, 17)
		local points = Trace.cells(preview:at(1, 11, 17), line.path)
		expect(points[1]).toEqual({ x = 11.5, z = 17.5, floor = 1 })
		expect(points[2]).toEqual({ x = 11, z = 19, floor = 1 })
		expect(#points).toBe(5)
	end)
end)

describe("Trace.joined", function()
	it("finds the drill that a new belt joins up to the Core", function()
		local before = kit.preview({ { "drill", 11, 17, S }, { "belt", 11, 19, S }, { "belt", 11, 20, S } })
		local after = kit.preview({ { "drill", 11, 17, S }, { "belt", 11, 19, S }, { "belt", 11, 20, S } })
		after:run({ kind = "Place", typeId = "belt", floor = 1, x = 11, z = 21, rot = S, tier = 1 })
		local joined = Trace.joined(before, after, 1)
		expect(#joined).toBe(1)
		expect(joined[1].from.typeId).toBe("drill")
		expect(joined[1].path[#joined[1].path].typeId).toBe("core")
	end)

	it("leaves out a drill that already got there", function()
		local entries: kit.Entries =
			{ { "drill", 11, 17, S }, { "belt", 11, 19, S }, { "belt", 11, 20, S }, { "belt", 11, 21, S } }
		local before, after = kit.preview(entries), kit.preview(entries)
		after:run({ kind = "Place", typeId = "belt", floor = 1, x = 3, z = 3, rot = S, tier = 1 })
		expect(#Trace.joined(before, after, 1)).toBe(0)
	end)
end)
