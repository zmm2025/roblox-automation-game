--!strict

local Pick = require("../../../src/client/guide/Pick")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- The Build bar once more than seven buildings are unlocked: the Crafter, Item Lift and Generator are under More.
local BAR = { "drill", "belt", "forge", "splitter", "bridge", "cracker", "sorter" }

local function how(part: string, isBuilding: boolean, mode: string): string
	local made = Pick.how(part, BAR, isBuilding, mode)
	return `{made.line} {made.action} {made.anchor}`
end

describe("a part on the Build bar", function()
	it("is picked by its slot's key with a keyboard, in build mode or not", function()
		expect(how("forge", false, "mouse")).toBe("pick_step Slot3 nil")
		expect(how("forge", true, "mouse")).toBe("pick_step_building Slot3 slot3")
	end)

	it("is picked from the bar by touch, and stepped to with a gamepad", function()
		expect(how("forge", false, "touch")).toBe("pick_step Slot3 build")
		expect(how("forge", true, "touch")).toBe("pick_step_building Slot3 slot3")
		expect(how("forge", false, "gamepad")).toBe("pick_step ToggleBuild build")
		expect(how("forge", true, "gamepad")).toBe("pick_step_building NextSlot slot3")
	end)
end)

-- The guide used to say the Build key in build mode too, which closes it, and pointed at a button that isn't there.
describe("a part under More", function()
	it("is found by More's key, never by the key that closes Build", function()
		expect(how("assembler", false, "mouse")).toBe("pick_step Slot8 nil")
		expect(how("assembler", true, "mouse")).toBe("pick_step_more Slot8 slot8")
		expect(how("lift", true, "gamepad")).toBe("pick_step_building OpenMenu slot8")
	end)

	it("is found by tapping Build, then More", function()
		expect(how("generator", false, "touch")).toBe("pick_step Slot8 build")
		expect(how("generator", true, "touch")).toBe("pick_step_more Slot8 slot8")
	end)
end)

describe("a bar that hasn't loaded", function()
	it("falls back to the Build button", function()
		local made = Pick.how("drill", {}, false, "mouse")
		expect(made.action).toBe("ToggleBuild")
		expect(made.line).toBe("pick_step")
	end)
end)
