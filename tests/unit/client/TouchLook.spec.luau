--!strict
-- When a small button's touch area comes, goes and changes: never while the button pops up, and never under a finger.

local TouchLook = require("../../../src/client/ui/TouchLook")
local TouchRule = require("../../../src/client/ui/TouchRule")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

type Part = TouchLook.Part
type Box = TouchRule.Box

local PHONE: Box = { left = 0, top = 0, right = 667, bottom = 375 }
-- The Tip chip, at rest.
local WIDE, TALL = 153, 23

-- A button drawn at a share of its size about one spot.
local function sized(share: number): Box
	return {
		left = 300 - WIDE * share / 2,
		top = 200 - TALL * share / 2,
		right = 300 + WIDE * share / 2,
		bottom = 200 + TALL * share / 2,
	}
end

local function part(box: Box): Part
	return {
		track = { area = nil, tall = nil, settled = nil },
		root = "hud",
		box = box,
		inside = PHONE,
		takes = true,
		held = false,
	}
end

-- How tall a part's area is once the button is at rest, in points. Its area is a share of it, and grows with it.
local function tallAtRest(of: Part): number
	return assert(of.track.area, "it has no area").height * TALL
end

-- Up from nothing, a little too far, and back to its size, as a chip pops up.
local function pop(seconds: number): number
	local share = math.min(seconds / 0.3, 1)
	return if share >= 1 then 1 else math.max(share * (1 + 0.6 * (1 - share)), 0.01)
end

describe("a button that is popping up", function()
	it("has no area until it is at its size, whenever it is looked at", function()
		for start = 0.01, 0.29, 0.02 do
			local chip = part(sized(1))
			for look = 0, 12 do
				local share = pop(start + look * 0.05)
				chip.box = sized(share)
				local isSoon = TouchLook.look({ chip }, false)
				if chip.track.area then
					local tall = tallAtRest(chip)
					if tall > TouchRule.LEAST * 1.07 then
						error(`an area of {tall} points, worked out at {share} of its size`)
					end
				elseif not isSoon then
					error("it has no area, and isn't looked at again soon")
				end
			end
			expect(math.abs(tallAtRest(chip) - TouchRule.LEAST) < 0.01).toBe(true)
		end
	end)

	it("has none at the first look, however big it is", function()
		-- Without the wait these come to 147 and 293 points.
		for _, share in { 0.3, 0.15 } do
			local chip = part(sized(share))
			expect(TouchLook.look({ chip }, false)).toBe(true)
			expect(chip.track.area).toBe(nil)
		end
	end)

	it("keeps its area through a slow breath", function()
		local chip = part(sized(1))
		TouchLook.look({ chip }, false)
		for beat = 0, 40 do
			chip.box = sized(1 + 0.04 * math.sin(beat / 3))
			TouchLook.look({ chip }, false)
			if beat > 0 then
				expect(chip.track.area ~= nil).toBe(true)
			end
		end
	end)
end)

describe("a button that is pressed", function()
	it("gets no area until it is let go", function()
		local chip = part(sized(0.5))
		chip.held = true
		for _ = 1, 5 do
			chip.box = sized(1)
			expect(TouchLook.look({ chip }, false)).toBe(true)
			expect(chip.track.area).toBe(nil)
		end
		chip.held = false
		expect(TouchLook.look({ chip }, false)).toBe(false)
		expect(math.abs(tallAtRest(chip) - TouchRule.LEAST) < 0.01).toBe(true)
	end)

	it("keeps the one it has, whatever would take it away or change it", function()
		local chip = part(sized(1))
		TouchLook.look({ chip }, false)
		TouchLook.look({ chip }, false)
		local area = assert(chip.track.area, "it has no area")
		chip.held = true
		local near = part({ left = 300, top = 214, right = 400, bottom = 260 })
		near.takes = false
		local changes: { () -> { Part } } = {
			-- It bounces.
			function()
				chip.box = sized(1.25)
				return { chip }
			end,
			-- It is drawn big enough by itself.
			function()
				chip.box = sized(2)
				return { chip }
			end,
			-- Another button comes up beside it.
			function()
				chip.box = sized(1)
				return { chip, near }
			end,
			-- It is scrolled out of its list.
			function()
				chip.inside = { left = 0, top = 300, right = 667, bottom = 375 }
				return { chip }
			end,
		}
		for _, change in changes do
			TouchLook.look(change(), false)
			expect(chip.track.area).toBe(area)
		end
		-- And all of that counts once it is let go.
		chip.held = false
		TouchLook.look({ chip }, false)
		TouchLook.look({ chip }, false)
		expect(chip.track.area).toBe(nil)
	end)
end)

describe("what holds an area back", function()
	-- A small button and a big one just under it, both at rest.
	local function two(): (Part, Part)
		local chip = part(sized(1))
		local big = part({ left = 200, top = 214, right = 400, bottom = 274 })
		big.root = "screen"
		TouchLook.look({ chip, big }, false)
		return chip, big
	end

	it("is a button beside it, but not one behind an open screen", function()
		local chip, big = two()
		TouchLook.look({ chip, big }, false)
		expect(assert(chip.track.area, "it has no area").y * TALL + 188.5 + tallAtRest(chip) <= 214 + 1e-6).toBe(true)
		TouchLook.look({ chip, big }, true)
		expect(math.abs(assert(chip.track.area, "it has no area").y * TALL + 10.5) < 1e-6).toBe(true)
	end)

	it("is not a row that is scrolled out of sight", function()
		local chip, big = two()
		big.root = "hud"
		big.inside = { left = 0, top = 300, right = 667, bottom = 375 }
		TouchLook.look({ chip, big }, false)
		expect(math.abs(assert(chip.track.area, "it has no area").y * TALL + 10.5) < 1e-6).toBe(true)
	end)
end)
