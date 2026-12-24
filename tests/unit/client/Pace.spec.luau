--!strict

local Pace = require("../../../src/client/guide/Pace")
local Steps = require("../../../src/client/guide/Steps")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function step(id: string, changes: { [string]: any }?): Steps.Step
	local made: any = { id = id }
	for key, value in (changes or {}) :: { [string]: any } do
		made[key] = value
	end
	return made
end

-- A player, from time 0, with what's in each call's `changes`.
local function player()
	local pace = Pace.new()
	local input: Pace.Input = { now = 0, step = nil, built = 0, held = nil, dragging = false }
	local said = {}
	-- Moves the clock on to `at`, a tenth of a second at a time, with `changes` from the start. Returns the id said. A
	-- step or a part in hand of `false` is none.
	function said.at(at: number, changes: { [string]: any }?): string?
		for key, value in (changes or {}) :: { [string]: any } do
			(input :: any)[key] = if value == false and key ~= "dragging" then nil else value
		end
		local shown: Steps.Step? = nil
		repeat
			input.now = math.min(input.now + 0.1, at)
			shown = pace:update(input)
		until input.now >= at
		return if shown then shown.id else nil
	end
	function said.build()
		input.built += 1
	end
	return said
end

describe("a step", function()
	it("is shown at once", function()
		local said = player()
		expect(said.at(0.1, { step = step("mine_ore") })).toBe("mine_ore")
	end)

	it("is nothing when there is no step", function()
		local said = player()
		expect(said.at(0.1, { step = step("mine_ore") })).toBe("mine_ore")
		expect(said.at(0.2, { step = false })).toBe(nil)
	end)

	it("stays while its part is in hand, until something is built", function()
		local said = player()
		local drill = step("place_drill", { target = "drillSpot", part = "drill" })
		expect(said.at(0.1, { step = drill, held = "drill" })).toBe("place_drill")
		expect(said.at(5, { step = step("mine_ore", { target = "ore" }) })).toBe("place_drill")
		said.build()
		expect(said.at(5.1)).toBe(nil)
		expect(said.at(6.5)).toBe("mine_ore")
	end)

	it("stops saying how to pick its part once that is in hand, with no place marked for it either", function()
		local pace = Pace.new()
		local pick = step("place_crafter", { pick = "assembler", part = "assembler" })
		local place = step("place_crafter", { part = "assembler" })
		local function shown(now: number, made: Steps.Step, held: string?): Steps.Step?
			return pace:update({ now = now, step = made, built = 0, held = held, dragging = false })
		end
		expect(shown(0, pick, nil)).toBe(pick)
		expect(shown(0.1, place, "assembler")).toBe(place)
	end)

	it("stays while a belt is being dragged", function()
		local said = player()
		expect(said.at(0.1, { step = step("draw_belt", { target = "beltPath", part = "belt" }) })).toBe("draw_belt")
		expect(said.at(3, { dragging = true, step = step("watch") })).toBe("draw_belt")
		expect(said.at(3.1, { dragging = false })).toBe("watch")
	end)

	it("waits a beat after building before the next", function()
		local said = player()
		expect(said.at(0.1, { step = step("draw_belt", { target = "beltPath" }) })).toBe("draw_belt")
		said.build()
		expect(said.at(0.5, { step = step("watch") })).toBe(nil)
		expect(said.at(1.5)).toBe("watch")
	end)

	it("doesn't wait when building leaves the step as it was", function()
		local said = player()
		local belt = step("draw_belt", { target = "beltPath" })
		expect(said.at(0.1, { step = belt })).toBe("draw_belt")
		said.build()
		expect(said.at(0.2, { step = step("draw_belt", { target = "beltPath" }) })).toBe("draw_belt")
	end)
end)

describe("a step's key", function()
	it("is the same for the same step, and none for no step", function()
		expect(Pace.keyOf(step("mine_ore", { target = "ore" }))).toBe(Pace.keyOf(step("mine_ore", { target = "ore" })))
		expect(Pace.keyOf(step("mine_ore", { target = "ore" }))).never.toBe(Pace.keyOf(step("first_sale")))
		expect(Pace.keyOf(nil)).toBe(nil)
	end)
end)
