--!strict

local NoticeLane = require("../../../src/client/ui/NoticeLane")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- A phone in landscape, 843 by 428 points, with nothing open.
local function phone(changes: { [string]: any }): NoticeLane.Input
	local made: any = {
		height = 428,
		topRowBottom = 70,
		usualTop = 122,
		gap = 6,
		floor = 404,
		panel = nil,
		rows = 1,
		rowHeight = 32,
		rowGap = 8,
		chip = nil,
	}
	for key, value in changes do
		made[key] = value
	end
	return made
end

local function bottomOf(input: NoticeLane.Input, lane: NoticeLane.Lane): number
	local chip = input.chip or 0
	return if input.chip then lane.chipTop + chip * lane.scale else lane.top + input.rowHeight * lane.scale
end

describe("NoticeLane.place", function()
	it("puts the toasts where they usually go when nothing is in the way", function()
		local lane = NoticeLane.place(phone({}))
		expect(lane.top).toBe(122)
		expect(lane.scale).toBe(1)
	end)

	it("goes below the guide's banner", function()
		local lane = NoticeLane.place(phone({ topRowBottom = 70, guideBottom = 150 }))
		expect(lane.top).toBe(156)
		expect(NoticeLane.place(phone({ guideBottom = 0 })).top).toBe(122)
	end)

	it("goes below the chips across the top", function()
		expect(NoticeLane.place(phone({ topRowBottom = 150 })).top).toBe(156)
	end)

	it("puts the chip under the toasts", function()
		local lane = NoticeLane.place(phone({ rows = 2, chip = 42 }))
		expect(lane.chipTop).toBe(122 + 32 * 2 + 8 + 6)
	end)

	it("keeps clear of the card for something new, shrinking if it has to", function()
		-- The card in build mode on a phone starts at 211.
		local input = phone({ rows = 2, chip = 42, floor = 211 })
		local lane = NoticeLane.place(input)
		expect(bottomOf(input, lane) <= 211 - 6 + 0.001).toBe(true)
		-- It moves up first.
		expect(lane.top).toBe(76)
		expect(lane.scale).toBe(1)
		local tight = phone({ rows = 2, chip = 42, floor = 160 })
		local shrunk = NoticeLane.place(tight)
		expect(bottomOf(tight, shrunk) <= 160 - 6 + 0.001).toBe(true)
		expect(shrunk.scale < 1).toBe(true)
		expect(shrunk.scale >= NoticeLane.SMALLEST).toBe(true)
	end)

	it("never runs into an open panel on a phone", function()
		-- Settings and the Shop on a phone: 272 tall, in the middle.
		local panel = { top = (428 - 272) / 2, bottom = (428 + 272) / 2 }
		local input = phone({ panel = panel, rows = 1, chip = 42, floor = 428 })
		local lane = NoticeLane.place(input)
		local above = bottomOf(input, lane) <= panel.top
		local below = lane.top >= panel.bottom
		expect(above or below).toBe(true)
		expect(below).toBe(true)
		expect(lane.hidden).toBe(false)
	end)

	it("waits for a panel to close when it leaves no room", function()
		-- A short window drawn with the phone layout: 350 tall, Settings from 43 to 315.
		local input = phone({
			height = 350,
			topRowBottom = 40,
			panel = { top = 43, bottom = 315 },
			floor = 326,
			rows = 2,
		})
		expect(NoticeLane.place(input).hidden).toBe(true)
		expect(NoticeLane.place(phone({ height = 350, rows = 2 })).hidden).toBe(false)
		expect(NoticeLane.place(phone({ height = 350, panel = { top = 43, bottom = 315 }, rows = 0 })).hidden).toBe(
			false
		)
	end)

	it("never runs into an open panel on a big screen", function()
		local panel = { top = (664 - 520) / 2, bottom = (664 + 520) / 2 }
		local input = phone({
			height = 664,
			topRowBottom = 0,
			usualTop = 148,
			floor = 664,
			panel = panel,
			rows = 2,
			rowHeight = 50,
		})
		local lane = NoticeLane.place(input)
		expect(lane.top + (50 * 2 + 8) * lane.scale <= panel.top or lane.top >= panel.bottom).toBe(true)
	end)

	it("goes above a panel when it all fits there", function()
		local input = phone({ height = 664, topRowBottom = 10, panel = { top = 100, bottom = 600 }, floor = 664 })
		local lane = NoticeLane.place(input)
		expect(lane.top).toBe(16)
		expect(lane.scale).toBe(1)
	end)
end)
