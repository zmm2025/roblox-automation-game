--!strict
-- Every tool goes on and off the same way, and a key only acts on a building that is picked.

local ToolKeys = require("../../../src/client/build/ToolKeys")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local TOOLS = { "move", "upgrade", "remove" }

describe("ToolKeys.decide", function()
	it("turns any tool on from placing, and off again with the same key or button", function()
		for _, tool in TOOLS do
			expect(ToolKeys.decide({ tool = "place", key = tool, target = nil })).toBe("on")
			expect(ToolKeys.decide({ tool = tool, key = tool, target = nil })).toBe("off")
		end
	end)

	it("swaps straight from one tool to another", function()
		expect(ToolKeys.decide({ tool = "remove", key = "upgrade", target = nil })).toBe("on")
		expect(ToolKeys.decide({ tool = "upgrade", key = "move", target = nil })).toBe("on")
	end)

	it("acts on the picked building, whose card and buttons are about it, with every tool", function()
		for _, tool in TOOLS do
			expect(ToolKeys.decide({ tool = "place", key = tool, target = 4 })).toBe("act")
		end
	end)
end)
