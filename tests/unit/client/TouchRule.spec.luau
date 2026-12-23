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

describe("a button's touch area", function()
	it("is what is drawn when that is big enough", function()
		local drawn = box(100, 100, 44, 60)
		expect(TouchRule.isSmall(drawn)).toBe(false)
		expect(TouchRule.area(drawn, {}, PHONE)).toEqual(drawn)
	end)

	it("is 44 by 44 about the middle of a smaller one", function()
		-- The event chip's Go button.
		local drawn = box(300, 18, 42, 20)
		expect(TouchRule.isSmall(drawn)).toBe(true)
		expect(TouchRule.area(drawn, {}, PHONE)).toEqual(box(299, 6, 44, 44))
	end)

	it("grows only the way it is short", function()
		-- The Tip chip: wide enough already.
		expect(TouchRule.area(box(200, 200, 153, 23), {}, PHONE)).toEqual(box(200, 189.5, 153, 44))
	end)

	it("shares the gap between two small ones, and no more", function()
		local first, second = box(100, 100, 30, 44), box(136, 100, 30, 44)
		local a = TouchRule.area(first, { second }, PHONE)
		local b = TouchRule.area(second, { first }, PHONE)
		expect(a.right).toBe(133)
		expect(b.left).toBe(133)
		-- What each can't have between them it has on its other side.
		expect(a.right - a.left).toBe(44)
		expect(b.right - b.left).toBe(44)
	end)

	it("is cut short between two others rather than reach over them", function()
		local left, middle, right = box(100, 100, 30, 30), box(134, 100, 30, 30), box(168, 100, 30, 30)
		local area = TouchRule.area(middle, { left, right }, PHONE)
		expect(area.left).toBe(132)
		expect(area.right).toBe(166)
		expect(area.bottom - area.top).toBe(44)
	end)

	it("takes the whole gap beside a big one, and never goes over it", function()
		-- Pause beside Upgrade on the card.
		local upgrade, pause = box(100, 200, 150, 39), box(254, 200, 33, 39)
		local area = TouchRule.area(pause, { upgrade }, PHONE)
		expect(area.left >= upgrade.right).toBe(true)
		expect(area.right - area.left).toBe(44)
		expect(overlaps(area, upgrade)).toBe(false)
	end)

	it("keeps two that are corner to corner apart", function()
		local first, second = box(100, 100, 20, 20), box(130, 124, 20, 20)
		local a = TouchRule.area(first, { second }, PHONE)
		local b = TouchRule.area(second, { first }, PHONE)
		expect(overlaps(a, b)).toBe(false)
	end)

	it("stays on the screen and in the list it is in, and is still 44 there", function()
		-- A tip at the very bottom, and the gear in the corner.
		local tip = TouchRule.area(box(250, 348, 150, 23), {}, PHONE)
		expect(tip.bottom <= 375).toBe(true)
		expect(tip.bottom - tip.top).toBe(44)
		local gear = TouchRule.area(box(630, 2, 36, 36), {}, PHONE)
		expect(gear).toEqual(box(623, 0, 44, 44))
	end)

	it("counts what is drawn even where it is cut off", function()
		-- A row half scrolled out of its list.
		local list = box(0, 100, 300, 200)
		local area = TouchRule.area(box(10, 290, 200, 30), {}, list)
		expect(area.bottom).toBe(320)
		expect(area.bottom - area.top).toBe(44)
	end)

	it("isn't held back by the card it is on, or by what is on it", function()
		local card = box(90, 90, 300, 80)
		local drawn = box(100, 100, 20, 20)
		expect(TouchRule.area(drawn, { card }, PHONE)).toEqual(box(88, 88, 44, 44))
		expect(TouchRule.area(drawn, { box(104, 104, 8, 8) }, PHONE)).toEqual(box(88, 88, 44, 44))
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
					areas[index] = TouchRule.area(one, others, PHONE)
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
