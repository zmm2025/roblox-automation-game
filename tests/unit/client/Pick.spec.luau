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

-- What a step about a building that is there already says, by what is in hand: `hand` is a part, "carry" or a tool.
local function on(
	which: (hand: Pick.Hand, part: string?) -> Pick.How,
	mode: string,
	isBuilding: boolean,
	hand: string?,
	part: string?
): string
	local isPart = hand ~= nil and table.find(BAR, hand) ~= nil
	local made = which({
		mode = mode,
		isBuilding = isBuilding,
		tool = if hand == nil or isPart then "place" elseif hand == "carry" then "move" else hand,
		part = if isPart then hand else nil,
		carry = if hand == "carry" then "forge" else nil,
	}, part or "forge")
	return `{made.line} {made.action} {made.anchor}`
end

describe("a paused machine", function()
	it("is set going from its card outside build mode", function()
		for _, mode in { "mouse", "touch", "gamepad" } do
			expect(on(Pick.resume, mode, false)).toBe("resume_part PauseHere nil")
		end
	end)

	-- A tap moved the part in hand about, and the card up was the part's.
	it("has Build closed first with anything in hand, however they play", function()
		for _, hand in { "belt", "forge", "remove", "carry" } do
			expect(on(Pick.resume, "mouse", true, hand)).toBe("resume_part_building ToggleBuild done")
			expect(on(Pick.resume, "gamepad", true, hand)).toBe("resume_part_building ToggleBuild done")
			expect(on(Pick.resume, "touch", true, hand)).toBe("resume_part_building ToggleBuild build")
		end
		-- With nothing in hand a tap still brings its card up, and the pointer can't get to that card's button.
		expect(on(Pick.resume, "touch", true)).toBe("resume_part PauseHere nil")
		expect(on(Pick.resume, "mouse", true)).toBe("resume_part_building ToggleBuild done")
	end)
end)

describe("a machine to turn round", function()
	it("is turned where it stands with a key, once nothing is in hand", function()
		expect(on(Pick.turn, "mouse", false)).toBe("turn_part Move nil")
		expect(on(Pick.turn, "mouse", true, "belt")).toBe("turn_part Move tool_Move")
		expect(on(Pick.turn, "mouse", true, "move")).toBe("turn_part_aim Rotate nil")
		expect(on(Pick.turn, "mouse", true)).toBe("turn_part_aim Rotate nil")
		expect(on(Pick.turn, "gamepad", false)).toBe("turn_part ToggleBuild build")
		expect(on(Pick.turn, "gamepad", true, "belt")).toBe("turn_part Move tool_Move")
		expect(on(Pick.turn, "gamepad", true)).toBe("turn_part_aim Rotate nil")
	end)

	it("is moved by touch, which has no key for it", function()
		expect(on(Pick.turn, "touch", false)).toBe("turn_part ToggleBuild build")
		expect(on(Pick.turn, "touch", true)).toBe("turn_part_tool nil tool_Move")
		expect(on(Pick.turn, "touch", true, "belt")).toBe("turn_part_tool nil tool_Move")
		expect(on(Pick.turn, "touch", true, "move")).toBe("turn_part_aim Rotate nil")
		expect(on(Pick.turn, "touch", true, "carry")).toBe("turn_part_carry Rotate rotate")
	end)

	-- It said how to turn what was in hand, with the arrow on the other one.
	it("isn't the one in hand when that is another", function()
		expect(on(Pick.turn, "touch", true, "carry", "drill")).toBe("turn_part_tool nil tool_Move")
		expect(on(Pick.turn, "mouse", true, "carry", "drill")).toBe("turn_part Move tool_Move")
		expect(on(Pick.turn, "gamepad", true, "carry", "drill")).toBe("turn_part Move tool_Move")
	end)
end)

describe("clearing a belt", function()
	local function clear(mode: string, isBuilding: boolean, tool: string?): string
		local made = Pick.clear({
			mode = mode,
			isBuilding = isBuilding,
			tool = tool or "place",
			part = nil,
			carry = nil,
		})
		return `{made.line} {made.action} {made.anchor}`
	end

	it("is one key with a keyboard, in build mode or not", function()
		expect(clear("mouse", false)).toBe("clear_belt Clear nil")
		expect(clear("mouse", true)).toBe("clear_belt Clear tool_Clear")
	end)

	it("takes Build first by touch and with a gamepad", function()
		expect(clear("touch", false)).toBe("clear_belt_build ToggleBuild build")
		expect(clear("touch", true)).toBe("clear_belt Clear tool_Clear")
		expect(clear("gamepad", false)).toBe("clear_belt_build ToggleBuild build")
	end)

	it("says to point at the belt once the tool is on", function()
		for _, mode in { "mouse", "touch", "gamepad" } do
			expect(clear(mode, true, "clear")).toBe("clear_belt_aim Place nil")
		end
	end)
end)
