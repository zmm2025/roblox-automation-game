--!strict
-- Whole simulated games of layers 1 to 3 with the Shop button's mark and the tips running beside them (nudged.luau):
-- a player with cash for something is told so before long, quietly, and never twice at once. To see when each came up:
--   NUDGED_LIST=1 lune run tests/run Nudged

local process = require("@lune/process")

local harness = require("../../harness")
local nudged = require("./nudged")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- The longest there may be cash for something that nothing has said, and the least time between two.
local MOST_SECONDS = 60
local APART_SECONDS = 20

local PLAYERS: { { name: string, options: nudged.Options } } = {
	{
		name = "a keen player who looks in the Shop when the mark comes up",
		options = { persona = "active", seed = 1, lastLayer = 3, opensAfter = 5 },
	},
	{
		name = "an idle player who only looks to buy",
		options = { persona = "idle", seed = 1, lastLayer = 3 },
	},
	{
		name = "a player who never buys anything there, though they look",
		options = { persona = "active", seed = 1, lastLayer = 2, opensAfter = 5, neverShops = true },
	},
}

describe("With cash to spend, out of Build mode", function()
	for _, player in PLAYERS do
		it(`{player.name} is told so, once at a time`, function()
			local played = nudged.play(player.options)
			local longest, closest = nudged.worst(played)
			if process.env.NUDGED_LIST then
				print(`\n{player.name}, {played.seconds // 60} minutes:\n{nudged.list(played)}`)
				local gap = if longest then `{longest.seconds} s ({longest.what})` else "none"
				print(`Longest with nothing said: {gap}. Closest two: {closest} s.`)
			end
			expect(#played.said > 0).toBe(true)
			expect(longest == nil or longest.seconds <= MOST_SECONDS).toBe(true)
			expect(closest >= APART_SECONDS).toBe(true)
			-- Each tip once.
			local times: { [string]: number } = {}
			for _, one in played.said do
				times[one.what] = (times[one.what] or 0) + 1
				expect(one.what == "mark" or times[one.what] == 1).toBe(true)
			end
		end)
	end
end)
