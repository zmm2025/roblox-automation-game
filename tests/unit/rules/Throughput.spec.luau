--!strict

local Throughput = require("../../../src/shared/rules/Throughput")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("Throughput", function()
	it("gives a Drill's ore a minute at each Mk", function()
		local kind, rate = Throughput.of("drill", 1)
		expect(kind).toBe("rate")
		expect(rate).toBe(30)
		expect(select(2, Throughput.of("drill", 2))).toBe(60)
		expect(select(2, Throughput.of("drill", 3))).toBe(120)
	end)

	it("gives what a machine makes a minute, keeping up with two Drills of its Mk", function()
		expect(select(2, Throughput.of("forge", 1))).toBe(60)
		expect(select(2, Throughput.of("forge", 2))).toBe(120)
		expect(select(2, Throughput.of("cracker", 3))).toBe(240)
	end)

	it("gives a Generator's boost in percent", function()
		local kind, boost = Throughput.of("generator", 2)
		expect(kind).toBe("boost")
		expect(boost).toBe(10)
	end)

	it("says nothing for a Mk that doesn't exist, or a building without any", function()
		expect((Throughput.of("drill", 9))).toBe(nil)
		expect((Throughput.of("cash_portal", 1))).toBe(nil)
	end)
end)
