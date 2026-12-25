--!strict

local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("the Rebuild button", function()
	local label = uikit.new().load("src/client/ui/hud/RebuildLabel")

	it("says what the next press costs, and what is left for later", function()
		expect(label({ price = 1200, changes = 3, left = 0 })).toBe("Rebuild $1.2K")
		expect(label({ price = 1200, changes = 3, left = 30_000 })).toBe("Rebuild $1.2K (+$30K later)")
	end)

	it("never says $0", function()
		expect(label({ price = 0, changes = 3, left = 0 })).toBe("Rebuild for Free")
		expect(label({ price = 0, changes = 3, left = 1000 })).toBe("Rebuild Free (+$1K later)")
		-- What was in the way can pay back more than what goes down costs.
		expect(label({ price = -40, changes = 3, left = 0 })).toBe("Rebuild for Free")
	end)

	it("says what the next part costs when there isn't the cash for any of it", function()
		expect(label({ price = 0, changes = 0, left = 1000, next = 40 })).toBe("Next part: $40")
	end)

	it("names the layer that the rest waits for", function()
		expect(label({ price = 0, changes = 0, left = 1000, waitsFor = 4 })).toBe("Layer 4 comes first")
	end)
end)
