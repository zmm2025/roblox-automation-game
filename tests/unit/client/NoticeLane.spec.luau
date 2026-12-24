--!strict

local NoticeLane = require("../../../src/client/ui/NoticeLane")
local PanelFit = require("../../../src/client/ui/PanelFit")
local Scaling = require("../../../src/client/ui/Scaling")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- The column on a monitor: from just above the bottom edge at 700 up to no higher than 330.
local function lane(rows: { number }): NoticeLane.Lane
	return NoticeLane.place({ top = 330, bottom = 700, gap = 8, rows = rows })
end

describe("the notices' column", function()
	it("stacks each thing over the last, from the bottom of the column, at full size", function()
		-- A tip, the card for a find, the Look chip, the stuck-line chip, and a toast.
		local placed = lane({ 36, 96, 44, 38, 40 })
		expect(placed.scale).toBe(1)
		expect(placed.hidden).toBe(false)
		expect(placed.tops).toEqual({ 664, 560, 508, 462, 414 })
	end)

	it("never has two things in the same place", function()
		local rows = { 36, 96, 44, 38, 40 }
		local placed = lane(rows)
		for index = 2, #rows do
			expect(placed.tops[index] + rows[index] * placed.scale <= placed.tops[index - 1]).toBe(true)
		end
	end)

	it("puts a toast alone at the foot of the column", function()
		local placed = lane({ 40 })
		expect(placed.tops).toEqual({ 660 })
		expect(placed.scale).toBe(1)
	end)

	it("draws everything smaller, together, when the column is too short for it all", function()
		local rows = { 36, 142, 44, 38, 58 }
		local placed = NoticeLane.place({ top = 420, bottom = 700, gap = 8, rows = rows })
		expect(placed.hidden).toBe(false)
		expect(placed.scale < 1).toBe(true)
		expect(placed.scale >= NoticeLane.SMALLEST).toBe(true)
		-- The top one still starts inside the column.
		expect(placed.tops[#rows] >= 420 - 0.001).toBe(true)
	end)

	it("keeps a card's glow clear of the rows above and below it, and of the bar", function()
		-- A tip, a find's card with its glow, and a toast, over a build bar whose top is at 700.
		local rows, pads = { 36, 96, 40 }, { 0, 17, 0 }
		for _, top in { 300, 520 } do
			local placed = NoticeLane.place({ top = top, bottom = 692, gap = 8, rows = rows, pads = pads })
			local s = placed.scale
			local glowTop, glowBottom = placed.tops[2] - 17 * s, placed.tops[2] + (96 + 17) * s
			-- The tip's top is below the glow, and the toast's bottom above it, by the gap.
			expect(placed.tops[1] - glowBottom >= 8 * s - 0.001).toBe(true)
			expect(glowTop - (placed.tops[3] + 40 * s) >= 8 * s - 0.001).toBe(true)
			expect(placed.tops[1] + 36 * s <= 692 + 0.001).toBe(true)
			expect(placed.tops[3] >= top - 0.001).toBe(true)
		end
		-- With the card at the bottom, its glow stays above the bar.
		local alone = NoticeLane.place({ top = 300, bottom = 692, gap = 8, rows = { 96 }, pads = { 17 } })
		expect(alone.tops[1] + 96 + 17 <= 692).toBe(true)
	end)

	it("waits when there isn't room even at its smallest", function()
		local placed = NoticeLane.place({ top = 170, bottom = 190, gap = 4, rows = { 28, 28 } })
		expect(placed.hidden).toBe(true)
		expect(NoticeLane.place({ top = 170, bottom = 172, gap = 4, rows = { 28 } }).hidden).toBe(true)
	end)

	it("is not hidden when nothing is showing", function()
		local placed = NoticeLane.place({ top = 170, bottom = 160, gap = 4, rows = {} })
		expect(placed.hidden).toBe(false)
		expect(placed.scale).toBe(1)
	end)

	it("leaves the top right to the quest cards", function()
		expect(NoticeLane.TOP_RIGHT).toEqual({ "order", "guide", "rush" })
	end)
end)

describe("a line in the strip over an open screen", function()
	-- The guide's line at each layout's size, and a toast, over a window whose outline starts at `below`.
	local ROWS =
		{ { top = 6, row = 34, outline = 3 }, { top = 2, row = 24, outline = 3 }, { top = 6, row = 40, outline = 3 } }

	local function over(
		row: { top: number, row: number, outline: number },
		below: number,
		smallest: number?
	): NoticeLane.Lane
		return NoticeLane.overScreen({
			top = row.top,
			row = row.row,
			outline = row.outline,
			below = below,
			smallest = smallest,
		})
	end

	it("goes at the top at full size when the screen's window is well below it", function()
		local placed = over(ROWS[1], 96)
		expect(placed.tops).toEqual({ 6 })
		expect(placed.scale).toBe(1)
		expect(placed.hidden).toBe(false)
	end)

	it("keeps all of it, outline too, on the screen and off the window", function()
		for _, row in ROWS do
			for below = 20, 120 do
				local placed = over(row, below)
				if not placed.hidden then
					local outline = row.outline * placed.scale
					expect(placed.tops[1] - outline >= NoticeLane.CLEAR - 1e-6).toBe(true)
					local foot = placed.tops[1] + row.row * placed.scale + outline
					expect(foot <= below - NoticeLane.CLEAR + 1e-6).toBe(true)
				end
			end
		end
	end)

	it("is drawn smaller rather than over the window", function()
		-- The Shop on a 1080p monitor's Studio viewport: 40 from the top, with its outline over that.
		local placed = over(ROWS[1], 36)
		expect(placed.hidden).toBe(false)
		expect(placed.scale).toBeCloseTo(0.8, 0.001)
	end)

	it("waits when the window leaves it no room", function()
		expect(over(ROWS[1], 20).hidden).toBe(true)
		-- Or when it would be smaller there than it may be.
		expect(over(ROWS[1], 36, 0.85).hidden).toBe(true)
	end)

	it("keeps the guide's words at 12 pixels or more over the Shop, on every screen it is meant for", function()
		for _, screen in
			{
				{ width = 1530, height = 692, touch = false },
				{ width = 1528, height = 546, touch = false },
				{ width = 1528, height = 488, touch = false },
				{ width = 1920, height = 1080, touch = false },
				{ width = 1366, height = 768, touch = false },
				{ width = 1280, height = 720, touch = false },
				{ width = 1180, height = 820, touch = true },
				{ width = 844, height = 390, touch = true },
				{ width = 667, height = 375, touch = true },
			}
		do
			local scaling = Scaling.compute(screen.width, screen.height, screen.touch)
			local scale, compact = scaling.scale, scaling.compact
			local fit = PanelFit.place({
				width = screen.width / scale,
				height = screen.height / scale,
				strip = { left = 164 / scale, right = screen.width / scale, height = 58 / scale },
				panel = if compact then { width = 560, height = 272 } else { width = 780, height = 520 },
				margin = if compact then 6 else 16,
			})
			local text = if compact then 14 else 19
			local placed = over(ROWS[if compact then 2 else 1], fit.top - 4 * fit.scale, 12 / (text * scale))
			if placed.hidden then
				error(`the guide's line has no room over the Shop at {screen.width} by {screen.height}`)
			end
			expect(text * placed.scale * scale >= 12 - 1e-6).toBe(true)
		end
	end)

	it("shows the guide's line while a toast has no room there, and the toast otherwise", function()
		-- Screens much wider than they are tall, with the Shop at its full size, and a toast of one line and of two.
		for _, screen in
			{
				{ width = 1528, height = 546 },
				{ width = 1528, height = 488 },
				{ width = 2560, height = 1080 },
				{ width = 3440, height = 1440 },
			}
		do
			local scale = Scaling.compute(screen.width, screen.height, false).scale
			local fit = PanelFit.place({
				width = screen.width / scale,
				height = screen.height / scale,
				strip = { left = 164 / scale, right = screen.width / scale, height = 58 / scale },
				panel = { width = 780, height = 520 },
				margin = 16,
			})
			local below = fit.top - 4 * fit.scale
			local one, two = over(ROWS[3], below), over({ top = 6, row = 58, outline = 3 }, below)
			expect(one.hidden).toBe(false)
			expect(two.hidden).toBe(true)
			expect(NoticeLane.toastFirst(true, one.hidden)).toBe(true)
			-- Held until the Shop closes, so the line, which has room, shows meanwhile.
			expect(NoticeLane.toastFirst(true, two.hidden)).toBe(false)
			expect(over(ROWS[1], below, 12 / (19 * scale)).hidden).toBe(false)
		end
		expect(NoticeLane.toastFirst(false, false)).toBe(false)
	end)

	it("stays in the middle, or as near it as what is beside it lets it", function()
		expect(NoticeLane.across(640, 400, 150, 1200)).toBe(640)
		expect(NoticeLane.across(370, 500, 190, 733)).toBe(440)
		expect(NoticeLane.across(640, 800, 150, 973)).toBe(573)
		-- Wider than its room: in the middle of that.
		expect(NoticeLane.across(370, 900, 190, 733)).toBe(461.5)
	end)
end)
