--!strict
-- The pretend place that the server and clients run in for tests. It has to give the same game every run.

local harness = require("../../harness")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- The seed the server rolled a player's pickaxe luck from.
local function luckSeed(options: any): number
	local session = place.start(options)
	local player = session:join()
	session:run(0.5)
	return session.server("src/server/play/MiningService").toolsOf(player).seed
end

describe("the place", function()
	it("starts a server and lets a player in without yielding, so nothing is left to finish later", function()
		-- A script first loaded inside one of the game's coroutines used to hand control back halfway, and Lune
		-- finished it whenever the file had been read. Now and then that was after the player joined, so their data
		-- never loaded.
		local loaded = false
		local thread = coroutine.create(function()
			local session = place.start({ play = true, quiet = true })
			local player = session:join()
			session:run(0.5)
			loaded = session.server("src/server/play/PlayerData").get(player) ~= nil
		end)
		local ok, problem = coroutine.resume(thread)
		expect(problem).toBe(nil)
		expect(ok).toBe(true)
		expect(coroutine.status(thread)).toBe("dead")
		expect(loaded).toBe(true)
	end)

	it("rolls the same luck from the same seed every run", function()
		local first = luckSeed({ play = true, quiet = true, seed = 5 })
		expect(luckSeed({ play = true, quiet = true, seed = 5 })).toBe(first)
		expect(luckSeed({ play = true, quiet = true })).toBe(luckSeed({ play = true, quiet = true }))
		expect(luckSeed({ play = true, quiet = true, seed = 6 })).never.toBe(first)
	end)
end)
