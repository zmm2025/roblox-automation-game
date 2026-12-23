--!strict

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local Boards = require("../../src/shared/content/LeaderboardBoards")
local WorldConfig = require("../../src/shared/WorldConfig")
local harness = require("../harness")
local describe, it, expect = harness.describe, harness.it, harness.expect

local bounds = {}
for _, asset in serde.decode("json", fs.readFile("assets/source/leaderboard/manifest.json")).assets do
	bounds[asset.id] = asset.bounds_studs
end

describe("Top Level leaderboard stands", function()
	it("seats every badge on its plinth and both feet on the deck", function()
		expect(bounds.board.min[3]).toBe(0)
		for _, stand in Boards.stands do
			local overlap = bounds.board.max[3] - Boards.badgeY - bounds[stand.badge].min[3]
			expect(overlap >= 0 and overlap < 0.2).toBe(true)
		end
	end)

	it("keeps every foot on the same slab, beyond the walkway and apart from its neighbours", function()
		local w, d = bounds.board.size[1] / 2, bounds.board.size[2] / 2
		local stageX, _, stageZ = WorldConfig.stageXYZ()
		for i, stand in Boards.stands do
			local x, z = Boards.position(stand.angle)
			local yaw = math.rad(stand.angle)
			for _, u in { -w, w } do
				for _, v in { -d, d } do
					local px = x + u * math.cos(yaw) + v * math.sin(yaw)
					local pz = z - u * math.sin(yaw) + v * math.cos(yaw)
					expect(pz > 151).toBe(true)
					expect(math.abs(px) * math.sqrt(3) / 2 + pz / 2 < WorldConfig.LEDGE_APOTHEM).toBe(true)
					expect((px - stageX) ^ 2 + (pz - stageZ) ^ 2 > 30 ^ 2).toBe(true)
				end
			end
			for j = 1, i - 1 do
				local a, b = Boards.position(Boards.stands[j].angle)
				expect((x - a) ^ 2 + (z - b) ^ 2 > 4 * (w ^ 2 + d ^ 2)).toBe(true)
			end
		end
	end)
end)
