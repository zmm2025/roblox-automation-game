--!strict

local LabelLayout = require("../../../src/client/ui/LabelLayout")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 0.01
end

describe("LabelLayout.pixels", function()
	it("draws a label as big as its studs, up close", function()
		-- 2 studs high, 10 studs away, 70 degrees, 685 pixels: about 98 pixels.
		local width, height = LabelLayout.pixels(9, 2, 10, 70, 685)
		local perStud = 685 / (2 * 10 * math.tan(math.rad(35)))
		expect(near(height, 2 * perStud)).toBe(true)
		expect(near(width, 9 * perStud)).toBe(true)
	end)

	it("keeps a label readable far away, at any zoom, in the same shape", function()
		local width, height = LabelLayout.pixels(9, 2, 300, 70, 428)
		expect(near(height, LabelLayout.MIN_HEIGHT)).toBe(true)
		expect(near(width / height, 4.5)).toBe(true)
		expect(near(select(2, LabelLayout.pixels(2, 2, 300, 70, 428, 40)), 40)).toBe(true)
	end)
end)

describe("how big a label gets close up", function()
	it("is capped, in the same shape", function()
		-- 2 studs high and 10 studs away would be about 98 pixels: far bigger than the HUD's own chips.
		local width, height = LabelLayout.pixels(9, 2, 10, 70, 685, nil, 28)
		expect(near(height, 28)).toBe(true)
		expect(near(width / height, 4.5)).toBe(true)
	end)

	it("leaves a label between its least and its most alone", function()
		local _, free = LabelLayout.pixels(9, 2, 60, 70, 685, 10)
		local _, capped = LabelLayout.pixels(9, 2, 60, 70, 685, 10, 40)
		expect(free > 10 and free < 40).toBe(true)
		expect(near(capped, free)).toBe(true)
	end)

	it("never goes below the least, even when the most is lower", function()
		-- On a small screen the most, which follows the UI's scale, can come out under the least.
		local _, height = LabelLayout.pixels(9, 2, 10, 70, 685, 26, 17)
		expect(near(height, 26)).toBe(true)
	end)

	it("has a most no taller than a chip in the HUD", function()
		expect(LabelLayout.MAX_HEIGHT <= 40).toBe(true)
		expect(LabelLayout.MAX_HEIGHT >= LabelLayout.MIN_HEIGHT).toBe(true)
	end)
end)

describe("LabelLayout.covered", function()
	-- The top strip across the screen, and the cash under Roblox's buttons.
	local areas = {
		{ left = 0, top = 0, right = 1528, bottom = 58 },
		{ left = 13, top = 62, right = 313, bottom = 138 },
	}
	local function label(x: number, y: number): LabelLayout.Rect
		return { x = x, y = y, width = 120, height = 26, priority = 2 }
	end

	it("says a label under the top strip or the cash is covered", function()
		expect(LabelLayout.covered(label(700, 40), areas)).toBe(true)
		expect(LabelLayout.covered(label(250, 100), areas)).toBe(true)
		-- Only partly under it counts.
		expect(LabelLayout.covered(label(700, 68), areas)).toBe(true)
	end)

	it("leaves a label clear of them alone", function()
		expect(LabelLayout.covered(label(700, 300), areas)).toBe(false)
		expect(LabelLayout.covered(label(400, 100), areas)).toBe(false)
		expect(LabelLayout.covered(label(700, 300), {})).toBe(false)
	end)
end)

describe("LabelLayout.liftedCovered", function()
	-- The quest card, at the top right.
	local areas = { { left = 1500, top = 70, right = 1900, bottom = 300 } }
	local sign: LabelLayout.Rect = { x = 1600, y = 330, width = 120, height = 28, priority = 3 }

	it("hides a sign that a lift puts under the quest card", function()
		expect(LabelLayout.covered(sign, areas)).toBe(false)
		expect(LabelLayout.liftedCovered(sign, 1.5, areas)).toBe(true)
	end)

	it("leaves a sign that isn't lifted, or is lifted clear of the card, alone", function()
		expect(LabelLayout.liftedCovered(sign, 0, areas)).toBe(false)
		local clear = table.clone(sign)
		clear.x = 1000
		expect(LabelLayout.liftedCovered(clear, 1.5, areas)).toBe(false)
	end)
end)

describe("LabelLayout.cutAtBottom", function()
	local function label(y: number): LabelLayout.Rect
		return { x = 500, y = y, width = 190, height = 30, priority = 2 }
	end

	it("says a label half off the bottom of the screen is cut", function()
		expect(LabelLayout.cutAtBottom(label(860), 865)).toBe(true)
		expect(LabelLayout.cutAtBottom(label(875), 865)).toBe(true)
	end)

	it("leaves a label wholly on or wholly off the screen alone", function()
		expect(LabelLayout.cutAtBottom(label(800), 865)).toBe(false)
		expect(LabelLayout.cutAtBottom(label(900), 865)).toBe(false)
	end)
end)

describe("which badges have their words", function()
	local function badge(x: number, depth: number): LabelLayout.Badge
		return { x = x, y = 300, height = 26, depth = depth }
	end

	it("gives words to the nearest few and an icon to the rest", function()
		local badges =
			{ badge(100, 90), badge(200, 20), badge(300, 60), badge(400, 35), badge(500, 120), badge(600, 45) }
		local wordy = LabelLayout.wordy(badges, nil)
		expect(wordy).toEqual({ false, true, false, true, false, true })
		local count = 0
		for _, has in wordy do
			count += if has then 1 else 0
		end
		expect(count).toBe(LabelLayout.MOST_WORDY)
	end)

	it("gives them all words when there are only a few", function()
		expect(LabelLayout.wordy({ badge(100, 90), badge(200, 20) }, nil)).toEqual({ true, true })
		expect(LabelLayout.wordy({}, nil)).toEqual({})
	end)

	it("gives the one under the pointer its words too, however far away", function()
		local badges =
			{ badge(100, 90), badge(200, 20), badge(300, 60), badge(400, 35), badge(500, 120), badge(600, 45) }
		local wordy = LabelLayout.wordy(badges, { x = 505, y = 310 })
		expect(wordy).toEqual({ false, true, false, true, true, true })
		-- A pointer over none of them changes nothing.
		expect(LabelLayout.wordy(badges, { x = 505, y = 500 })).toEqual({ false, true, false, true, false, true })
	end)
end)

describe("LabelLayout.stack", function()
	it("leaves labels that don't touch where they are", function()
		local lifts = LabelLayout.stack({
			{ x = 100, y = 100, width = 80, height = 20, priority = 1 },
			{ x = 300, y = 100, width = 80, height = 20, priority = 1 },
		})
		expect(lifts).toEqual({ 0, 0 })
	end)

	it("moves the less important of two overlapping labels up out of the way", function()
		local lifts = LabelLayout.stack({
			{ x = 100, y = 100, width = 120, height = 24, priority = 1 },
			{ x = 130, y = 104, width = 120, height = 24, priority = 3 },
		})
		expect(lifts).toEqual({ 1, 0 })
	end)

	it("keeps a machine's badge or icon in place and moves a lift or pad sign out of its way", function()
		expect(LabelLayout.BADGE > LabelLayout.SIGN).toBe(true)
		expect(LabelLayout.ICON > LabelLayout.SIGN).toBe(true)
		local lifts = LabelLayout.stack({
			{ x = 100, y = 100, width = 120, height = 24, priority = LabelLayout.SIGN },
			{ x = 130, y = 104, width = 120, height = 24, priority = LabelLayout.BADGE },
		})
		expect(lifts).toEqual({ 1, 0 })
	end)

	it("stacks several in one place so that none overlap", function()
		local rects = {}
		for i = 1, 3 do
			rects[i] = { x = 200, y = 200, width = 100, height = 20, priority = 1 }
		end
		local lifts = LabelLayout.stack(rects)
		table.sort(lifts)
		expect(lifts).toEqual({ 0, 1, 2 })
	end)
end)

describe("LabelLayout.slide", function()
	local SCREEN = { left = 0, top = 0, right = 667, bottom = 375 }
	-- A button of the HUD in the middle of the screen.
	local AREA = { left = 300, top = 150, right = 360, bottom = 210 }

	local function at(x: number, y: number): LabelLayout.Rect
		return { x = x, y = y, width = 120, height = 45, priority = 1 }
	end

	local function moved(rect: LabelLayout.Rect, slide: LabelLayout.Slide): LabelLayout.Rect
		local other = table.clone(rect)
		other.x += slide.x
		other.y += slide.y
		return other
	end

	it("leaves a button that is clear where it is", function()
		expect(LabelLayout.slide(at(100, 100), { AREA }, SCREEN)).toEqual({ x = 0, y = 0 })
	end)

	it("moves one under the HUD by the least that is needed, sideways or up", function()
		local gap = LabelLayout.SLIDE_GAP
		-- Over the right of it, and over the top of it.
		expect(LabelLayout.slide(at(400, 180), { AREA }, SCREEN)).toEqual({ x = 20 + gap, y = 0 })
		expect(LabelLayout.slide(at(330, 135), { AREA }, SCREEN)).toEqual({ x = 0, y = -(7.5 + gap) })
	end)

	it("moves one down only when there is no other way", function()
		local gap = LabelLayout.SLIDE_GAP
		local strip = { left = 0, top = 0, right = 667, bottom = 60 }
		expect(LabelLayout.slide(at(330, 70), { strip }, SCREEN)).toEqual({ x = 0, y = 12.5 + gap })
		-- Far further to the side than down, and still to the side.
		local card = { left = 300, top = 0, right = 667, bottom = 60 }
		expect(LabelLayout.slide(at(330, 70), { card }, SCREEN)).toEqual({ x = -(90 + gap), y = 0 })
	end)

	it("keeps it clear of everything and on the screen, wherever it starts, within one and a half widths", function()
		local areas = {
			AREA,
			{ left = 365, top = 140, right = 470, bottom = 200 },
			{ left = 540, top = 230, right = 660, bottom = 370 },
			{ left = 0, top = 0, right = 667, bottom = 40 },
		}
		local slides, whole = 0, { left = 0, top = 0, right = 667, bottom = 375 }
		for x = 0, 660, 15 do
			for y = 0, 370, 15 do
				local rect = at(x, y)
				local slide = LabelLayout.slide(rect, areas, SCREEN)
				if slide == nil then
					error(`none at {x}, {y}`)
				elseif slide.x ~= 0 or slide.y ~= 0 then
					slides += 1
					local after = moved(rect, slide)
					expect(LabelLayout.covered(after, areas)).toBe(false)
					expect(after.x - 60 >= 0 and after.x + 60 <= 667).toBe(true)
					expect(after.y - 22.5 >= 0 and after.y + 22.5 <= 375).toBe(true)
					expect(math.sqrt(slide.x ^ 2 + slide.y ^ 2) <= 1.5 * 120).toBe(true)
				end
			end
		end
		expect(slides > 100).toBe(true)
		expect(LabelLayout.slide(at(330, 180), { whole }, SCREEN)).toBe(nil)
	end)

	it("gives none where it would have to go further", function()
		local wall = { left = 100, top = 0, right = 600, bottom = 375 }
		expect(LabelLayout.slide(at(350, 180), { wall }, SCREEN)).toBe(nil)
	end)

	it("doesn't hop between two sides as the camera sways", function()
		-- Tall, so that the ways out are left and right, as far as each other from the middle of it.
		local tall = { left = 300, top = 20, right = 360, bottom = 370 }
		local sides, before = 0, nil :: LabelLayout.Slide?
		for step = 0, 200 do
			local slide = LabelLayout.slide(at(330 + 12 * math.sin(step / 5), 180), { tall }, SCREEN, before)
			assert(slide, "it was hidden")
			if before and (before.x > 0) ~= (slide.x > 0) then
				sides += 1
			end
			before = slide
		end
		expect(sides).toBe(0)
		-- Carried far enough, it does change over: once.
		local last = LabelLayout.slide(at(330 + 40, 180), { tall }, SCREEN, { x = -96, y = 0 })
		expect(last).toEqual({ x = 360 + 60 + LabelLayout.SLIDE_GAP - 370, y = 0 })
	end)

	it("doesn't blink at the furthest it goes", function()
		local wall = { left = 0, top = 0, right = 400, bottom = 375 }
		-- It has to get to 466, and 180 is the furthest it goes to begin with.
		expect(LabelLayout.slide(at(285, 180), { wall }, SCREEN)).toBe(nil)
		expect(LabelLayout.slide(at(285, 180), { wall }, SCREEN, { x = 179, y = 0 })).toEqual({ x = 181, y = 0 })
	end)
end)

describe("LabelLayout.leastFor", function()
	it("is a thumb's height near by, and less and less further off", function()
		expect(LabelLayout.leastFor(0, 45, 26, 24, 60)).toBe(45)
		expect(LabelLayout.leastFor(24, 45, 26, 24, 60)).toBe(45)
		expect(LabelLayout.leastFor(42, 45, 26, 24, 60)).toBe(35.5)
		expect(LabelLayout.leastFor(60, 45, 26, 24, 60)).toBe(26)
		expect(LabelLayout.leastFor(500, 45, 26, 24, 60)).toBe(26)
	end)
end)
