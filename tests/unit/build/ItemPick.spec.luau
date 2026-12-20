--!strict
-- Which item on a belt the inspect card is about: picked near the pointer, and kept while the player follows it.

local ItemPick = require("../../../src/client/build/ItemPick")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function at(x: number): { x: number, y: number }
	return { x = x, y = 300 }
end

describe("ItemPick", function()
	it("picks the item nearest the pointer on a belt, and nothing off one", function()
		local state = ItemPick.new()
		expect(ItemPick.step(state, { now = 0, point = at(100), onBelt = true, pickedAway = nil, nearest = 7 })).toBe(7)
		expect(ItemPick.step(state, { now = 0.1, point = at(100), onBelt = false, pickedAway = 0, nearest = nil })).toBe(
			nil
		)
	end)

	it("stays on the item while the pointer follows it, even when another is nearer", function()
		local state = ItemPick.new()
		ItemPick.step(state, { now = 0, point = at(100), onBelt = true, pickedAway = nil, nearest = 7 })
		for frame = 1, 40 do
			local now = frame * 0.1
			local picked = ItemPick.step(
				state,
				{ now = now, point = at(100 + frame * 5), onBelt = true, pickedAway = 1, nearest = 8 }
			)
			expect(picked).toBe(7)
		end
	end)

	it("picks again once the pointer has been still for a while", function()
		local state = ItemPick.new()
		ItemPick.step(state, { now = 0, point = at(100), onBelt = true, pickedAway = nil, nearest = 7 })
		expect(ItemPick.step(state, { now = 1, point = at(100), onBelt = true, pickedAway = 2, nearest = 8 })).toBe(7)
		expect(
			ItemPick.step(
				state,
				{ now = ItemPick.STILL_SECONDS + 0.1, point = at(100), onBelt = true, pickedAway = 2.5, nearest = 8 }
			)
		).toBe(8)
		-- And keeps the new one for as long again.
		expect(
			ItemPick.step(
				state,
				{ now = ItemPick.STILL_SECONDS + 1, point = at(100), onBelt = true, pickedAway = 0.5, nearest = 9 }
			)
		).toBe(8)
	end)

	it("picks again when the item is gone or has got far from the pointer", function()
		local state = ItemPick.new()
		ItemPick.step(state, { now = 0, point = at(100), onBelt = true, pickedAway = nil, nearest = 7 })
		expect(ItemPick.step(state, { now = 0.1, point = at(110), onBelt = true, pickedAway = nil, nearest = 8 })).toBe(
			8
		)
		expect(
			ItemPick.step(
				state,
				{ now = 0.2, point = at(120), onBelt = true, pickedAway = ItemPick.KEEP + 1, nearest = 9 }
			)
		).toBe(9)
	end)
end)
