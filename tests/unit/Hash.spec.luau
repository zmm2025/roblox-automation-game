--!strict

local Hash = require("../../src/shared/sim/Hash")
local harness = require("../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- The expected values are MurmurHash3 x86_32 over the same numbers as little-endian 32-bit words.
describe("list", function()
	it("matches MurmurHash3", function()
		expect(Hash.list({})).toBe(0)
		expect(Hash.list({ 0 })).toBe(0x2362F9DE)
		expect(Hash.list({ 1, 2, 3 })).toBe(0xE9D78AD6)
		expect(Hash.list({ 0x21646C72 })).toBe(0x227915DB)
	end)

	it("depends on order", function()
		expect(Hash.list({ 3, 2, 1 })).toBe(0x289AB552)
	end)

	it("treats negative integers as two's complement", function()
		expect(Hash.list({ -1 })).toBe(0x76293B50)
		expect(Hash.list({ 0xFFFFFFFF })).toBe(0x76293B50)
	end)

	it("uses the seed", function()
		expect(Hash.list({ 0xFFFFFFFF, 0xFFFFFFFF }, 0x9747B28C)).toBe(0x7584C82B)
	end)
end)

describe("mix", function()
	it("gives the same result as list when finished", function()
		local hash = 0
		for _, value in { 1, 2, 3 } do
			hash = Hash.mix(hash, value)
		end
		expect(Hash.finish(hash, 3)).toBe(Hash.list({ 1, 2, 3 }))
	end)
end)
