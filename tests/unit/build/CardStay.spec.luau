--!strict
-- When the inspect card lets go of its building: the mouse at rest on the way to it, the building gone, or the player on
-- another floor.

local CardStay = require("../../../src/client/build/CardStay")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local FRAME = 1 / 60

describe("CardStay.isMoving", function()
	it("lets go of a mouse at rest after half a second, and not before", function()
		local motion = CardStay.newMotion()
		expect(CardStay.isMoving(motion, 10, { x = 100, y = 100 })).toBe(true)
		expect(CardStay.isMoving(motion, 10.45, { x = 100, y = 100 })).toBe(true)
		expect(CardStay.isMoving(motion, 10.5, { x = 100, y = 100 })).toBe(false)
		-- However long it rests.
		expect(CardStay.isMoving(motion, 60, { x = 100, y = 100 })).toBe(false)
		expect(CardStay.isMoving(motion, 60.1, { x = 104, y = 100 })).toBe(true)
	end)

	it("counts a slow hand as moving all the way", function()
		local motion = CardStay.newMotion()
		for frame = 0, 600 do
			-- 12 pixels a second: a fifth of a pixel a frame.
			expect(CardStay.isMoving(motion, frame * FRAME, { x = frame * 0.2, y = 0 })).toBe(true)
		end
	end)

	it("doesn't count a hand that trembles", function()
		local motion = CardStay.newMotion()
		local moving = true
		for frame = 0, 60 do
			moving = CardStay.isMoving(motion, frame * FRAME, { x = 100 + frame % 2, y = 100 })
		end
		expect(moving).toBe(false)
	end)
end)

describe("CardStay.isLeft", function()
	local drill = { typeId = "drill", floor = 5, x = 11, z = 14 }
	local function at(changes: { [string]: any }): any
		local other: any = table.clone(drill)
		for key, value in changes do
			other[key] = value
		end
		return other
	end

	it("keeps a building on the player's floor, upgraded or not", function()
		expect(CardStay.isLeft(drill, 2, at({ tier = 3 }), 2, 5)).toBe(false)
	end)

	it("lets go when the player is on another floor, or off the plot", function()
		expect(CardStay.isLeft(drill, 2, drill, 2, 6)).toBe(true)
		expect(CardStay.isLeft(drill, 2, drill, nil, nil)).toBe(true)
		expect(CardStay.isLeft(drill, 2, drill, 3, 5)).toBe(true)
	end)

	it("lets go when the building is gone, or its id is something else's", function()
		expect(CardStay.isLeft(drill, 2, nil, 2, 5)).toBe(true)
		expect(CardStay.isLeft(drill, 2, at({ typeId = "forge" }), 2, 5)).toBe(true)
		expect(CardStay.isLeft(drill, 2, at({ x = 3 }), 2, 5)).toBe(true)
		expect(CardStay.isLeft(drill, 2, at({ floor = 4 }), 2, 5)).toBe(true)
	end)
end)
