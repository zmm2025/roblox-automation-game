--!strict
-- A rare find's camera push ends on a click, a tap, Escape, Space or a gamepad's confirm or cancel button, and never on
-- walking or turning the camera.

local SkipPress = require("../../../src/client/juice/SkipPress")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("what ends a camera push", function()
	it("ends on a click, Escape, Space and a gamepad's A and B", function()
		expect(SkipPress.onBegin("MouseButton1", "Unknown")).toBe(true)
		expect(SkipPress.onBegin("Keyboard", "Escape")).toBe(true)
		expect(SkipPress.onBegin("Keyboard", "Space")).toBe(true)
		expect(SkipPress.onBegin("Gamepad1", "ButtonA")).toBe(true)
		expect(SkipPress.onBegin("Gamepad2", "ButtonB")).toBe(true)
	end)

	it("doesn't end on walking, turning the camera, or other keys", function()
		for _, key in { "W", "A", "S", "D", "Up", "Down", "Left", "Right", "LeftShift", "Q", "E", "F", "One" } do
			expect(SkipPress.onBegin("Keyboard", key)).toBe(false)
		end
		expect(SkipPress.onBegin("MouseButton2", "Unknown")).toBe(false)
		expect(SkipPress.onBegin("MouseMovement", "Unknown")).toBe(false)
		expect(SkipPress.onBegin("MouseWheel", "Unknown")).toBe(false)
		for _, key in { "Thumbstick1", "Thumbstick2", "ButtonL2", "ButtonR2", "DPadRight", "ButtonX", "ButtonY" } do
			expect(SkipPress.onBegin("Gamepad1", key)).toBe(false)
		end
		-- A touch is judged when it ends.
		expect(SkipPress.onBegin("Touch", "Unknown")).toBe(false)
	end)

	it("takes a short, still touch for a tap, and a drag for turning the camera", function()
		expect(SkipPress.isTap(3, 0.1)).toBe(true)
		expect(SkipPress.isTap(SkipPress.TAP_PIXELS + 1, 0.1)).toBe(false)
		expect(SkipPress.isTap(2, SkipPress.TAP_SECONDS + 0.1)).toBe(false)
	end)
end)
