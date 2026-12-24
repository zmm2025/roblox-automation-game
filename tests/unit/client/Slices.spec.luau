--!strict

local Slices = require("../../../src/client/guide/Slices")
local harness = require("../../harness")
local kit = require("../build/kit")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

local Flow = place.load("src/client/guide/Flow")

describe("work done in slices", function()
	it("stops at the first rest after its time is up, and goes on from there", function()
		local now, did = 0, 0
		local job = Slices.new(function(rest): string?
			for _ = 1, 10 do
				rest()
				did += 1
				now += 1
			end
			return "found"
		end, function()
			return now
		end)
		expect(job:run(4)).toBe(false)
		expect(did).toBe(4)
		expect(job.result).toBe(nil)
		expect(job:run(4)).toBe(false)
		expect(did).toBe(8)
		expect(job:run(4)).toBe(true)
		expect(did).toBe(10)
		expect(job.result).toBe("found")
		-- Done is done.
		expect(job:run(4)).toBe(true)
		expect(did).toBe(10)
	end)

	it("says once what went wrong, and doesn't go on", function()
		local job = Slices.new(function(): string?
			error("broken")
		end)
		expect((pcall(job.run, job, 1))).toBe(false)
		expect(job:run(1)).toBe(true)
		expect(job.result).toBe(nil)
	end)

	it("finds the same place for a Forge as all at once, one place in each slice", function()
		local preview = kit.preview({
			{ "drill", 11, 17, kit.S },
			{ "belt", 12, 19, kit.S },
			{ "belt", 12, 20, kit.S },
			{ "belt", 12, 21, kit.S },
		})
		local whole = Flow.forgeSpot(preview, 1)
		expect(whole).never.toBe(nil)
		local tick = 0
		local job = Slices.new(function(rest): any
			return Flow.forgeSpot(preview, 1, rest)
		end, function()
			tick += 1
			return tick
		end)
		local slices = 1
		while not job:run(1) do
			slices += 1
		end
		expect(slices > 5).toBe(true)
		expect(job.result.x).toBe(whole.x)
		expect(job.result.z).toBe(whole.z)
	end)
end)
