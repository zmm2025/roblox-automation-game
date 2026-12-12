--!strict

local Scaling = require("../../../src/client/ui/Scaling")
local TopRow = require("../../../src/client/ui/TopRow")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

type Form = TopRow.Form

-- The event chip: with its name and time, with only its time, and only its icon.
local function eventItem(height: number, full: number): TopRow.Item
	return {
		id = "event",
		forms = {
			{ width = full, height = height },
			{ width = height * 3.4, height = height },
			{ width = height * 1.1, height = height },
		},
	}
end

-- The Hyper Vein and overcharge chips, side by side or one over the other.
local function boostItem(height: number, vein: number, charge: number): TopRow.Item
	return {
		id = "boosts",
		forms = {
			{ width = vein + 8 + charge, height = height },
			{ width = math.max(vein, charge), height = height * 2 + 6 },
		},
	}
end

local function inputFor(compact: boolean, width: number, height: number, shown: TopRow.Shown, items): TopRow.Input
	local hud = if compact then TopRow.HUD.compact else TopRow.HUD.regular
	return {
		width = width,
		centre = width / 2 + hud.centreShift,
		top = hud.top,
		gap = 6,
		obstacles = TopRow.obstacles(compact, width, height, shown),
		items = items,
	}
end

-- Every chip at once, as wide as their longest words make them.
local function everything(compact: boolean): { TopRow.Item }
	local hud = if compact then TopRow.HUD.compact else TopRow.HUD.regular
	local scale = hud.event / 28
	return {
		eventItem(hud.event, 250 * scale),
		{ id = "power", forms = { { width = if compact then 182 else 296, height = hud.power } } },
		-- "Generators need fuel", with its icon.
		{
			id = "fuel",
			forms = { { width = hud.fuel * 1.46 + hud.fuel * 0.18 + hud.fuel * 0.5 * 9.6, height = hud.fuel } },
		},
		boostItem(hud.boost, 160 * scale, 120 * scale),
	}
end

local ALL: TopRow.Shown = { order = true, rush = true, gauge = true }

describe("the HUD's top row", function()
	it("puts everything in the middle, at its biggest, on a monitor", function()
		local input = inputFor(false, 1280, 664, ALL, everything(false))
		local placed = TopRow.place(input)
		expect(TopRow.overlapping(placed, input.obstacles)).toBe(false)
		expect(placed.event.form).toBe(1)
		expect(placed.boosts.form).toBe(1)
		expect(math.abs(placed.event.x + placed.event.width / 2 - 640) < 1).toBe(true)
		-- One under the other.
		expect(placed.power.y >= placed.event.y + placed.event.height).toBe(true)
		expect(placed.fuel.y >= placed.power.y + placed.power.height).toBe(true)
		expect(placed.boosts.y >= placed.fuel.y + placed.fuel.height).toBe(true)
	end)

	it("never overlaps the cards, the cash or each other on phones", function()
		for _, size in { { 800, 302 }, { 760, 344 }, { 667, 317 }, { 640, 300 } } do
			local scaling = Scaling.compute(size[1], size[2])
			expect(scaling.compact).toBe(true)
			local width, height = size[1] / scaling.scale, size[2] / scaling.scale
			for _, shown in
				{
					ALL,
					{ order = true, rush = false, gauge = true },
					{ order = false, rush = false, gauge = true },
				} :: { TopRow.Shown }
			do
				local input = inputFor(true, width, height, shown, everything(true))
				local placed = TopRow.place(input)
				expect(TopRow.overlapping(placed, input.obstacles)).toBe(false)
				for _, one in placed do
					expect(one.x >= 0 and one.x + one.width <= width).toBe(true)
				end
				-- The fuel hint under the power meter, and over the boost chips.
				expect(placed.fuel.y >= placed.power.y + placed.power.height).toBe(true)
				expect(placed.boosts.y >= placed.fuel.y + placed.fuel.height).toBe(true)
			end
		end
	end)

	it("shortens the event chip to its time, then to its icon, when there isn't room", function()
		local wide = TopRow.place({
			width = 800,
			centre = 400,
			top = 0,
			gap = 6,
			obstacles = {},
			items = { eventItem(28, 250) },
		})
		expect(wide.event.form).toBe(1)
		local narrower = TopRow.place({
			width = 800,
			centre = 400,
			top = 0,
			gap = 6,
			obstacles = {
				{ left = 0, top = 0, right = 330, bottom = 40 },
				{ left = 470, top = 0, right = 800, bottom = 40 },
			},
			items = { eventItem(28, 250) },
		})
		expect(narrower.event.form).toBe(2)
		local narrowest = TopRow.place({
			width = 800,
			centre = 400,
			top = 0,
			gap = 6,
			obstacles = {
				{ left = 0, top = 0, right = 370, bottom = 40 },
				{ left = 430, top = 0, right = 800, bottom = 40 },
			},
			items = { eventItem(28, 250) },
		})
		expect(narrowest.event.form).toBe(3)
		expect(narrowest.event.y).toBe(0)
	end)

	it("puts the Vein and overcharge chips one over the other when they don't fit side by side", function()
		local placed = TopRow.place({
			width = 800,
			centre = 400,
			top = 0,
			gap = 6,
			obstacles = {
				{ left = 0, top = 0, right = 280, bottom = 200 },
				{ left = 520, top = 0, right = 800, bottom = 200 },
			},
			items = { boostItem(24, 160, 120) },
		})
		expect(placed.boosts.form).toBe(2)
		expect(TopRow.overlapping(placed, {})).toBe(false)
	end)

	it("moves a chip down below whatever is in the way when even its smallest doesn't fit", function()
		local obstacles = {
			{ left = 0, top = 0, right = 395, bottom = 50 },
			{ left = 405, top = 0, right = 800, bottom = 50 },
		}
		local placed = TopRow.place({
			width = 800,
			centre = 400,
			top = 0,
			gap = 6,
			obstacles = obstacles,
			items = { eventItem(28, 250) },
		})
		expect(placed.event.y >= 50).toBe(true)
		expect(placed.event.form).toBe(1)
		expect(TopRow.overlapping(placed, obstacles)).toBe(false)
	end)

	it("stacks the stuck-line chip under the event chip, clear of the quest card, small and large", function()
		-- Studio's small window, and a big one.
		for _, size in { { 844, 428 }, { 1688, 685 } } do
			local scaling = Scaling.compute(size[1], size[2])
			local compact = scaling.compact
			local hud = if compact then TopRow.HUD.compact else TopRow.HUD.regular
			local width, height = size[1] / scaling.scale, size[2] / scaling.scale
			local stuckHeight = if compact then 30 else 46
			-- "Line stuck: click to find" with its icon, as Hud measures it.
			local stuck = {
				id = "stuck",
				forms = { { width = stuckHeight * 1.64 + stuckHeight * 0.5 * 12.5, height = stuckHeight } },
			}
			for _, shown in { ALL, { order = true, rush = false, gauge = true } } :: { TopRow.Shown } do
				local items = everything(compact)
				table.insert(items, stuck)
				local input = inputFor(compact, width, height, shown, items)
				local placed = TopRow.place(input)
				expect(TopRow.overlapping(placed, input.obstacles)).toBe(false)
				expect(placed.stuck.y >= placed.event.y + placed.event.height).toBe(true)
				-- In the top lane, clear of the middle of the screen where the player builds, even with every chip up.
				expect(placed.stuck.y + placed.stuck.height < height * 0.45).toBe(true)
				expect(placed.stuck.x >= 0 and placed.stuck.x + placed.stuck.width <= width).toBe(true)
			end
			-- With only the event chip, near the top: under it, or under the cash when it's too wide to go beside it.
			local alone = TopRow.place(inputFor(compact, width, height, ALL, { eventItem(hud.event, 250), stuck }))
			expect(alone.stuck.y >= alone.event.y + alone.event.height).toBe(true)
			expect(alone.stuck.y + alone.stuck.height < height * 0.3).toBe(true)
		end
	end)

	it("keeps out of something across the middle", function()
		local obstacles = { { left = 300, top = 0, right = 500, bottom = 30 } }
		local placed = TopRow.place({
			width = 800,
			centre = 400,
			top = 0,
			gap = 6,
			obstacles = obstacles,
			items = { eventItem(28, 250) },
		})
		expect(TopRow.overlapping(placed, obstacles)).toBe(false)
	end)
end)
