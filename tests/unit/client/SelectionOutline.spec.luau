--!strict

local HudLayout = require("../../../src/client/ui/HudLayout")
local SelectionOutline = require("../../../src/client/ui/SelectionOutline")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("the outline round what a gamepad has selected", function()
	it("gets smaller with its button, and is never bigger than its own size", function()
		expect(SelectionOutline.scale(0.5)).toBe(0.5)
		expect(SelectionOutline.scale(0.9)).toBe(0.9)
		expect(SelectionOutline.scale(1)).toBe(1)
		expect(SelectionOutline.scale(1.5)).toBe(1)
		expect(SelectionOutline.scale(2.4)).toBe(1)
	end)

	it("stops short of the next slot and the next build tool at 1920 x 1080", function()
		-- The interface's scale there.
		local scale = 1.5
		local reach = SelectionOutline.REACH * SelectionOutline.scale(scale)
		expect(reach < HudLayout.REGULAR.bar.slotGap * scale).toBe(true)
		expect(reach < HudLayout.REGULAR.bar.toolGap * scale).toBe(true)
	end)
end)
