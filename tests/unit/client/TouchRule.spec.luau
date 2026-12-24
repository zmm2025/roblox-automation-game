--!strict
-- How big an area a small button takes touches over: at least 44 by 44 points where there is room for it, and never over
-- another button.

local TouchRule = require("../../../src/client/ui/TouchRule")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

type Box = TouchRule.Box

local function box(left: number, top: number, width: number, height: number): Box
	return { left = left, top = top, right = left + width, bottom = top + height }
end

local function overlaps(a: Box, b: Box): boolean
	return a.left < b.right and b.left < a.right and a.top < b.bottom and b.top < a.bottom
end

local PHONE = box(0, 0, 667, 375)

-- The area of a button that has one.
local function areaOf(drawn: Box, others: { Box }, inside: Box?): Box
	return assert(TouchRule.area(drawn, others, inside), "it has no area")
end

describe("a button's touch area", function()
	it("is what is drawn when that is big enough", function()
		local drawn = box(100, 100, 44, 60)
		expect(TouchRule.isSmall(drawn)).toBe(false)
		expect(areaOf(drawn, {}, PHONE)).toEqual(drawn)
	end)

	it("is 44 by 44 about the middle of a smaller one", function()
		-- The event chip's Go button.
		local drawn = box(300, 18, 42, 20)
		expect(TouchRule.isSmall(drawn)).toBe(true)
		expect(areaOf(drawn, {}, PHONE)).toEqual(box(299, 6, 44, 44))
	end)

	it("grows only the way it is short", function()
		-- The Tip chip: wide enough already.
		expect(areaOf(box(200, 200, 153, 23), {}, PHONE)).toEqual(box(200, 189.5, 153, 44))
	end)

	it("shares the gap between two small ones, and no more", function()
		local first, second = box(100, 100, 30, 44), box(136, 100, 30, 44)
		local a = areaOf(first, { second }, PHONE)
		local b = areaOf(second, { first }, PHONE)
		expect(a.right).toBe(133)
		expect(b.left).toBe(133)
		-- What each can't have between them it has on its other side.
		expect(a.right - a.left).toBe(44)
		expect(b.right - b.left).toBe(44)
	end)

	it("is cut short between two others rather than reach over them", function()
		local left, middle, right = box(100, 100, 30, 30), box(134, 100, 30, 30), box(168, 100, 30, 30)
		local area = areaOf(middle, { left, right }, PHONE)
		expect(area.left).toBe(132)
		expect(area.right).toBe(166)
		expect(area.bottom - area.top).toBe(44)
	end)

	it("takes the whole gap beside a big one, and never goes over it", function()
		-- Pause beside Upgrade on the card.
		local upgrade, pause = box(100, 200, 150, 39), box(254, 200, 33, 39)
		local area = areaOf(pause, { upgrade }, PHONE)
		expect(area.left >= upgrade.right).toBe(true)
		expect(area.right - area.left).toBe(44)
		expect(overlaps(area, upgrade)).toBe(false)
	end)

	it("keeps two that are corner to corner apart", function()
		local first, second = box(100, 100, 20, 20), box(130, 124, 20, 20)
		local a = areaOf(first, { second }, PHONE)
		local b = areaOf(second, { first }, PHONE)
		expect(overlaps(a, b)).toBe(false)
	end)

	it("stays on the screen and in the list it is in, and is still 44 there", function()
		-- A tip at the very bottom, and the gear in the corner.
		local tip = areaOf(box(250, 348, 150, 23), {}, PHONE)
		expect(tip.bottom <= 375).toBe(true)
		expect(tip.bottom - tip.top).toBe(44)
		local gear = areaOf(box(630, 2, 36, 36), {}, PHONE)
		expect(gear).toEqual(box(623, 0, 44, 44))
	end)

	it("ends where its list does, and gives none of what is cut off back to the list", function()
		-- A row at rest just inside the list's end is still 44 tall.
		local list = box(0, 100, 300, 200)
		expect(areaOf(box(10, 268, 200, 30), {}, list)).toEqual(box(10, 256, 200, 44))
		-- Ten of its thirty points are scrolled out: seven more above it, as at any other time, and no more.
		expect(areaOf(box(10, 280, 200, 30), {}, list)).toEqual(box(10, 273, 200, 27))
		expect(areaOf(box(10, 90, 200, 30), {}, list)).toEqual(box(10, 100, 200, 27))
	end)

	it("is nothing for a button that is mostly or wholly scrolled out of its list", function()
		-- The Shop's Buy below the end of its list, and a tile in the Collection below its pane.
		local list = box(0, 60, 400, 250)
		expect(TouchRule.area(box(300, 311.2, 90, 38), {}, list)).toBe(nil)
		expect(TouchRule.area(box(20, 312, 30, 30), {}, list)).toBe(nil)
		expect(TouchRule.area(box(20, 26, 30, 30), {}, list)).toBe(nil)
		-- Two fifths of it can be seen, and then three fifths.
		expect(TouchRule.area(box(20, 298, 30, 30), {}, list)).toBe(nil)
		expect(TouchRule.area(box(20, 292, 30, 30), {}, list) ~= nil).toBe(true)
	end)

	it("isn't held back by what can't be seen of another list's buttons", function()
		local list = box(0, 60, 400, 250)
		expect(TouchRule.cut(box(20, 30, 60, 20), list)).toBe(nil)
		expect(TouchRule.cut(box(20, 50, 60, 20), list)).toEqual(box(20, 60, 60, 10))
		expect(TouchRule.cut(box(20, 80, 60, 20), list)).toEqual(box(20, 80, 60, 20))
	end)

	it("never lets go past the list what is scrolled anywhere in it", function()
		local list = box(0, 60, 400, 250)
		for _, tall in { 14, 21, 30, 38, 43 } do
			for top = 0, 340, 0.5 do
				local drawn = box(300, top, 60, tall)
				local area = TouchRule.area(drawn, {}, list)
				local seen = math.min(drawn.bottom, list.bottom) - math.max(drawn.top, list.top)
				if area == nil then
					expect(seen < tall / 2).toBe(true)
				else
					expect(seen >= tall / 2 and area.top >= list.top and area.bottom <= list.bottom).toBe(true)
					-- And never more of the list than it needs when it is whole.
					local extra = (area.bottom - area.top) - seen
					expect(extra <= TouchRule.LEAST - tall).toBe(true)
				end
			end
		end
	end)

	it("waits for a button that is still popping up", function()
		-- The Tip chip: at its first look, on its way up, almost there, and there.
		expect(TouchRule.isSame(nil, 23, 0.005)).toBe(false)
		expect(TouchRule.isSame(7, 23, 0.005)).toBe(false)
		expect(TouchRule.isSame(22.7, 23, 0.005)).toBe(false)
		expect(TouchRule.isSame(23, 23, 0.005)).toBe(true)
		-- A card that breathes, five parts in a hundred.
		expect(TouchRule.isSame(23, 24.1, 0.06)).toBe(true)
	end)

	it("isn't held back by the card it is on, or by what is on it", function()
		local card = box(90, 90, 300, 80)
		local drawn = box(100, 100, 20, 20)
		expect(areaOf(drawn, { card }, PHONE)).toEqual(box(88, 88, 44, 44))
		expect(areaOf(drawn, { box(104, 104, 8, 8) }, PHONE)).toEqual(box(88, 88, 44, 44))
	end)

	it("never reaches over anything else, whatever is round it", function()
		-- Rows and columns of buttons of every size, some of them too close for 44 points each.
		for _, size in { 8, 20, 33, 43, 50 } do
			for _, gap in { 0, 2, 7, 15, 40 } do
				local all: { Box } = {}
				for row = 0, 3 do
					for column = 0, 4 do
						table.insert(all, box(40 + column * (size + gap), 40 + row * (size + gap), size, size))
					end
				end
				local areas: { Box } = {}
				for index, one in all do
					local others = table.clone(all)
					table.remove(others, index)
					areas[index] = areaOf(one, others, PHONE)
				end
				for index, area in areas do
					for other = 1, #all do
						if other ~= index and (overlaps(area, all[other]) or overlaps(area, areas[other])) then
							error(`button {index} reaches over button {other}, {size} wide and {gap} apart`)
						end
					end
				end
			end
		end
	end)
end)
