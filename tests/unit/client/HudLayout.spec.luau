--!strict
-- Where the HUD puts everything: nothing persistent overlaps anything else on any screen it is meant for, the middle
-- of the screen stays clear, and whatever stays up in the top centre ends within the top 12% of the screen (18% on a
-- phone).

local EdgeAim = require("../../../src/client/ui/EdgeAim")
local HudLayout = require("../../../src/client/ui/HudLayout")
local NoticeLane = require("../../../src/client/ui/NoticeLane")
local PickerLayout = require("../../../src/client/ui/hud/PickerLayout")
local Scaling = require("../../../src/client/ui/Scaling")
local TopRow = require("../../../src/client/ui/TopRow")
local Visuals = require("../../../src/shared/content/Visuals")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

type Screen = { name: string, width: number, height: number, touch: boolean }

-- Roblox's top bar, as measured in Studio: its own buttons end 164 pixels in, and it is 58 pixels tall.
local ROBLOX_BUTTONS, TOP_BAR = 164, 58

local SCREENS: { Screen } = {
	{ name = "the owner's Studio viewport", width = 1528, height = 546, touch = false },
	{ name = "the same window, shorter", width = 1528, height = 488, touch = false },
	{ name = "1080p", width = 1920, height = 1080, touch = false },
	{ name = "a laptop", width = 1366, height = 768, touch = false },
	{ name = "720p", width = 1280, height = 720, touch = false },
	{ name = "a tablet", width = 1180, height = 820, touch = true },
	{ name = "a phone", width = 844, height = 390, touch = true },
	{ name = "a small phone", width = 667, height = 375, touch = true },
	{ name = "a wide phone with a short screen", width = 780, height = 360, touch = true },
	-- Less the notch, on both sides, and the bar along the foot, as the HUD has it there.
	{ name = "a phone with a notch", width = 750, height = 369, touch = true },
	{ name = "a big phone with a notch", width = 814, height = 409, touch = true },
	{ name = "a wide, short phone", width = 800, height = 360, touch = true },
	{ name = "an ultrawide monitor", width = 3440, height = 1440, touch = false },
}

-- The least a finger needs, in points: see TouchRule.
local THUMB = 44

type Laid = {
	scale: number,
	compact: boolean,
	width: number,
	height: number,
	strip: HudLayout.Strip,
	jump: HudLayout.Rect?,
}

-- A screen in design pixels, with Roblox's top bar and, by touch, its jump button.
local function lay(screen: Screen): Laid
	local scaling = Scaling.compute(screen.width, screen.height, screen.touch)
	local scale = scaling.scale
	local width, height = screen.width / scale, screen.height / scale
	local jump: HudLayout.Rect? = nil
	if screen.touch then
		-- Roblox's jump button: 70 pixels on a phone and 120 on a tablet, in the bottom right corner.
		local size = if screen.height < 600 then 70 else 120
		local right, bottom = screen.width - (if screen.height < 600 then 25 else 50), screen.height - 20
		jump = {
			left = (right - size) / scale,
			top = (bottom - size) / scale,
			right = right / scale,
			bottom = bottom / scale,
		}
	end
	return {
		scale = scale,
		compact = scaling.compact,
		width = width,
		height = height,
		strip = { left = ROBLOX_BUTTONS / scale, right = width, height = TOP_BAR / scale },
		jump = jump,
	}
end

-- The notices' column, as Lane draws it: as wide as a toast may be, how far over the bottom edge it stands, and how high
-- it may reach.
local NOTICES = {
	regular = { width = 520, lift = 18, reach = 0.42 },
	compact = { width = 340, lift = 6, reach = 0.3 },
}

-- `slim` is how wide the goals need the slim quest cards to be, on a phone.
type Shown = { order: boolean, guide: boolean, rush: boolean, building: boolean, slim: number? }

local function place(screen: Screen, shown: Shown): (HudLayout.Placed, Laid)
	local laid = lay(screen)
	local placed = HudLayout.place({
		compact = laid.compact,
		width = laid.width,
		height = laid.height,
		strip = laid.strip,
		order = shown.order,
		guide = shown.guide,
		rush = shown.rush,
		building = shown.building,
		touch = screen.touch,
		jump = laid.jump,
		railButtons = HudLayout.RAIL,
		cardWidth = shown.slim,
	})
	return placed, laid
end

local EVERYTHING: Shown = { order = true, guide = true, rush = true, building = false }
local STATES: { Shown } = {
	EVERYTHING,
	{ order = true, guide = true, rush = false, building = false },
	{ order = true, guide = false, rush = false, building = false },
	{ order = false, guide = false, rush = false, building = false },
	{ order = true, guide = true, rush = true, building = true },
	{ order = true, guide = false, rush = false, building = true },
}

-- Every chip at once, as wide as Hud measures them at their longest: the event, the Hyper Vein, the overcharged
-- floor, the power meter and the fuel hint. From fullest to smallest.
local function chips(compact: boolean): { TopRow.Item }
	local h = HudLayout.of(compact).chip
	local function form(width: number): TopRow.Form
		return { width = math.ceil(width), height = h }
	end
	return {
		{ id = "event", forms = { form(h * 8.2), form(h * 3.1), form(h * 1.6) } },
		{ id = "vein", forms = { form(h * 6.3), form(h * 3.9) } },
		{ id = "overcharge", forms = { form(h * 5.6), form(h * 2.9) } },
		{ id = "power", forms = { form(if compact then 153 else 240), form(if compact then 81 else 128) } },
		{ id = "fuel", forms = { form(h * 9.5), form(h * 5.4), form(h * 2.6) } },
	}
end

-- The pointers at the edge of the screen: the guide's arrow, and the badges.
type Pointer = { half: number, gap: number }
local ARROW: Pointer, BADGE: Pointer = { half = 38, gap = 12 }, { half = 29, gap = 18 }
-- How wide the guide's line is with some words in it, on a phone.
local LINE = 235
-- More sizes for them, less any notch and the bar along the foot.
local MORE: { Screen } = {
	{ name = "a phone 915 wide", width = 915, height = 412, touch = true },
	{ name = "a phone 932 wide", width = 932, height = 430, touch = true },
	{ name = "a small tablet", width = 1024, height = 768, touch = true },
	{ name = "a low laptop window", width = 1366, height = 650, touch = false },
	{ name = "a wide monitor", width = 2560, height = 1080, touch = false },
}

-- The part of the screen that counts as its middle, across: the middle third, or the middle quarter on a phone, where
-- the cards on the right take a bigger share of a narrow screen.
local function middleOf(laid: Laid): (number, number)
	local share = if laid.compact then 1 / 8 else 1 / 6
	return laid.width * (0.5 - share), laid.width * (0.5 + share)
end

describe("the HUD's layout", function()
	it("uses the regular layout for a mouse and the phone layout for a phone", function()
		for _, screen in SCREENS do
			local laid = lay(screen)
			local phone = screen.touch and screen.height < 600
			if laid.compact ~= phone then
				error(`wrong layout for {screen.name}`)
			end
		end
	end)

	it("keeps everything on the screen", function()
		for _, screen in SCREENS do
			for _, shown in STATES do
				local placed, laid = place(screen, shown)
				for name, rect in HudLayout.rects(placed) do
					local inside = rect.left >= 0
						and rect.top >= 0
						and rect.right <= laid.width + 0.001
						and rect.bottom <= laid.height + 0.001
					if not inside then
						error(`{name} is off the screen on {screen.name}`)
					end
				end
			end
		end
	end)

	it("overlaps nothing with anything else", function()
		for _, screen in SCREENS do
			for _, shown in STATES do
				local placed, laid = place(screen, shown)
				local rects: { [string]: HudLayout.Rect? } = HudLayout.rects(placed)
				if shown.building then
					-- The menu slides away while building.
					rects.rail = nil
				end
				if shown.building and (laid.compact or screen.touch) then
					-- And so do the layer buttons, where building by touch needs their room.
					rects.gauge = nil
				end
				rects.guide = placed.guide :: HudLayout.Rect
				if laid.compact then
					-- On a phone the bag sits inside the cash's own space, beside what it earns each second.
					expect(HudLayout.overlaps(placed.bag, placed.cash)).toBe(true)
					expect(placed.bag.top >= placed.cash.top + HudLayout.COMPACT.cash.coin).toBe(true)
					rects.bag = nil
				end
				local names = {}
				for name in rects do
					table.insert(names, name)
				end
				table.sort(names)
				for index, name in names do
					for other = index + 1, #names do
						-- The guide's line hangs from the card, tucked a little under it.
						local hangs = (name == "guide" and names[other] == "order")
							or (name == "order" and names[other] == "guide")
						if
							not hangs
							and HudLayout.overlaps(rects[name] :: HudLayout.Rect, rects[names[other]] :: HudLayout.Rect)
						then
							error(`{name} overlaps {names[other]} on {screen.name}`)
						end
					end
				end
			end
		end
	end)

	it("puts the cash under Roblox's buttons and the gear in the top right corner, in both layouts", function()
		for _, screen in SCREENS do
			local placed, laid = place(screen, EVERYTHING)
			expect(placed.cash.top >= laid.strip.height).toBe(true)
			expect(placed.cash.left < laid.strip.left).toBe(true)
			expect(placed.gear.right > laid.width - 20).toBe(true)
			expect(placed.gear.top < 10).toBe(true)
			-- The Core Quest card is beside it, at the top.
			local order = placed.order :: HudLayout.Rect
			expect(order.top < 10).toBe(true)
			expect(order.right < placed.gauge.left).toBe(true)
		end
	end)

	it("keeps the Friend Boost chip by the cash, clear of the longest number and rate and of the bag", function()
		-- How wide words are for each point of their size, as Studio measures the display font.
		local NUMBER, RATE, BOOST = 3.21, 4.49, 2.14
		for _, compact in { false, true } do
			local cash, bag = HudLayout.of(compact).cash, HudLayout.of(compact).bag
			local chip = cash.boost
			local text = math.max(chip.height * 0.62, 13)
			local right = chip.left + HudLayout.chipWidth(chip.height, { chip.height * 0.82, text * BOOST })
			local top, bottom = chip.middle - chip.height / 2 - 2, chip.middle + chip.height / 2 + 2
			local words = cash.coin + 10
			expect(right <= cash.width).toBe(true)
			expect(top >= 0).toBe(true)
			if top < cash.coin - 4 then
				-- In the number's row, as big as it gets when it jumps.
				expect(words + cash.text * NUMBER * 1.2 < chip.left).toBe(true)
			end
			if bottom > cash.coin then
				expect(words + cash.rate * RATE * 1.25 < chip.left).toBe(true)
			end
			local bagTop = if bag.beside
				then cash.coin + cash.rateHeight - bag.height
				else cash.coin + cash.rateHeight + bag.gap
			expect(bottom < bagTop).toBe(true)
		end
	end)

	it("puts the Friend Boost chip just after the rate on a computer, and never moves it on a phone", function()
		local furthest = HudLayout.REGULAR.cash.boost.left
		local words = HudLayout.REGULAR.cash.coin + 10
		for rate = 40, 200, 4 do
			local left = HudLayout.boostLeft(false, words, rate)
			expect(left <= furthest).toBe(true)
			if left < furthest then
				expect(left >= words + rate * HudLayout.RATE_POP).toBe(true)
				expect(left <= words + rate * HudLayout.RATE_POP + 3).toBe(true)
			end
			expect(HudLayout.boostLeft(true, 40, rate)).toBe(HudLayout.COMPACT.cash.boost.left)
		end
	end)

	it("leaves the middle of the screen clear", function()
		for _, screen in SCREENS do
			local placed, laid = place(screen, EVERYTHING)
			-- From a fifth of the way down to where the build bar goes.
			local left, right = middleOf(laid)
			local middle = { left = left, right = right, top = laid.height * 0.2, bottom = laid.height * 0.75 }
			for name, rect in HudLayout.rects(placed) do
				if HudLayout.overlaps(rect, middle) then
					error(`{name} is in the middle of the screen on {screen.name}`)
				end
			end
			-- The guide's line hangs from the card on the right: at its longest it stays on the right half of the
			-- screen, and in the top third.
			local guide = placed.guide :: HudLayout.Rect
			expect(guide.left > laid.width / 2).toBe(true)
			expect(guide.bottom < laid.height / 3).toBe(true)
		end
	end)

	it("ends everything in the top centre within the top 12% of the screen, or 18% on a phone", function()
		for _, screen in SCREENS do
			for _, shown in STATES do
				local placed, laid = place(screen, shown)
				local limit = laid.height * (if laid.compact then 0.18 else 0.12)
				local placedChips = HudLayout.placeChips(laid.compact, laid.width, placed, chips(laid.compact))
				local obstacles = HudLayout.obstacles(placed)
				if TopRow.overlapping(placedChips, obstacles) then
					error(`a chip overlaps the HUD on {screen.name}`)
				end
				for id, chip in placedChips do
					if chip.y + chip.height > limit + 0.001 then
						error(`the {id} chip ends too low on {screen.name}`)
					end
					if chip.x < 0 or chip.x + chip.width > laid.width then
						error(`the {id} chip is off the screen on {screen.name}`)
					end
				end
				-- Nothing else that stays up is under them, in the middle.
				local left, right = middleOf(laid)
				local under = { left = left, right = right, top = limit, bottom = laid.height / 2 }
				for name, rect in HudLayout.rects(placed) do
					if HudLayout.overlaps(rect, under) then
						error(`{name} is under the top centre on {screen.name}`)
					end
				end
			end
		end
	end)

	it("puts every chip in one row on a monitor, even with all of them up", function()
		for _, screen in SCREENS do
			local placed, laid = place(screen, EVERYTHING)
			if not laid.compact then
				for id, chip in HudLayout.placeChips(false, laid.width, placed, chips(false)) do
					if chip.row ~= 1 then
						error(`the {id} chip is not in the first row on {screen.name}`)
					end
				end
			end
		end
	end)

	it("keeps the chips in the top bar where it is tall enough", function()
		local placed, laid = place(SCREENS[1], EVERYTHING)
		for _, chip in HudLayout.placeChips(false, laid.width, placed, chips(false)) do
			expect(chip.y >= 0 and chip.y + chip.height <= laid.strip.height).toBe(true)
		end
	end)

	it("leaves the top right to the quest cards alone", function()
		local allowed: { [string]: boolean } = {}
		for _, name in NoticeLane.TOP_RIGHT do
			allowed[name] = true
		end
		for _, screen in SCREENS do
			for _, shown in STATES do
				local placed, laid = place(screen, shown)
				for name in HudLayout.topRight(placed, laid.width) do
					if not allowed[name] then
						error(`{name} is in the top right on {screen.name}`)
					end
				end
			end
		end
	end)

	it("makes the menu's buttons on a phone wide enough for their words, and its counts clear of the bag", function()
		for _, screen in SCREENS do
			local placed, laid = place(screen, EVERYTHING)
			local rail = HudLayout.of(laid.compact).rail
			local across = math.min(rail.columns, HudLayout.RAIL)
			expect(placed.rail.right - placed.rail.left).toBe(rail.width * across + rail.gap * (across - 1))
			if laid.compact then
				-- "Collection" is 57 design pixels wide at the size of the words there, and its outline 2.3 more each side.
				expect(rail.width - 57 - 2 * 2.3 >= 6).toBe(true)
				expect(rail.size * laid.scale >= THUMB).toBe(true)
				-- A count is 24 tall, and its outline and the bag's are 3.
				expect(placed.rail.top + rail.dot - 12 - 3 >= placed.bag.bottom + 3).toBe(true)
				-- One row, for the thumbstick under it.
				expect(placed.rail.bottom - placed.rail.top).toBe(rail.size)
			else
				-- Square.
				expect(rail.width).toBe(rail.size)
			end
		end
	end)

	it("puts the notices at the bottom in the middle, clear of the cards and the build bar", function()
		for _, screen in SCREENS do
			for _, shown in STATES do
				local placed, laid = place(screen, shown)
				local look = if laid.compact then NOTICES.compact else NOTICES.regular
				local top, bottom, centre = NoticeLane.bounds({
					width = laid.width,
					height = laid.height,
					lift = look.lift,
					reach = look.reach,
					gap = 8,
					bar = placed.bar,
					banner = placed.banner,
					centreShift = HudLayout.of(laid.compact).centreShift,
					columnWidth = look.width,
					above = {
						placed.order,
						placed.guide,
						placed.rush,
						placed.cash,
						placed.bag,
						placed.rail,
						placed.tools,
					} :: any,
				})
				-- Below the middle of the screen's height, in the middle across, and room for a card and a toast.
				expect(top >= laid.height * 0.29).toBe(true)
				expect(math.abs(centre - laid.width / 2) <= 40).toBe(true)
				if bottom - top < (if laid.compact then 90 else 200) then
					error(
						`only {bottom - top} for the notices on {screen.name}, from {top} to {bottom} of {laid.height}`
					)
				end
				local bar = placed.bar
				if bar then
					expect(bottom <= bar.top).toBe(true)
				end
				local column = {
					left = centre - look.width / 2,
					right = centre + look.width / 2,
					top = top,
					bottom = bottom,
				}
				for _, name in { "order", "rush", "gauge", "gear", "cash" } do
					local rect = (placed :: any)[name]
					if rect and HudLayout.overlaps(column, rect) then
						error(`the notices cover the {name} on {screen.name}`)
					end
				end
			end
		end
	end)

	it("makes the Rush card slim along with the Core Quest card while building", function()
		for _, screen in SCREENS do
			local building = place(screen, { order = true, guide = false, rush = true, building = true })
			local order, rush = building.order :: HudLayout.Rect, building.rush :: HudLayout.Rect
			expect(rush.bottom - rush.top).toBe(order.bottom - order.top)
			expect(rush.right).toBe(order.right)
			expect(rush.left).toBe(order.left)
			expect(rush.top > order.bottom).toBe(true)
		end
	end)

	it("drops the banner in under the top bar without covering the cash or the cards", function()
		for _, screen in SCREENS do
			for _, shown in STATES do
				local placed, laid = place(screen, shown)
				local banner = placed.banner
				expect(banner.top >= laid.strip.height).toBe(true)
				expect(banner.left >= 0 and banner.right <= laid.width).toBe(true)
				-- Wide enough to read: the phone's banner is 360 at most, the regular one 520.
				expect(banner.right - banner.left >= (if laid.compact then 200 else 380)).toBe(true)
				local rects: { [string]: HudLayout.Rect? } = HudLayout.rects(placed)
				if not laid.compact then
					-- On a phone the guide's line is away while the banner is up: see HudClear.spec.
					rects.guide = placed.guide
				end
				for name, rect in rects do
					if HudLayout.overlaps(banner, rect :: HudLayout.Rect) then
						error(`the banner covers the {name} on {screen.name}`)
					end
				end
			end
		end
	end)

	it("draws the guide's arrow where it covers nothing else, beside Build in the corner if need be", function()
		-- Build in the corner of a computer's screen, with the layer buttons over it.
		local build = { left = 1178, top = 498, right = 1266, bottom = 586 }
		local places = HudLayout.arrowPlaces(build, 1280, 600)
		expect((HudLayout.arrowFor(places, {}) :: HudLayout.Arrow).turn).toBe(0)
		local layers = { left = 1198, top = 62, right = 1266, bottom = 490 }
		local beside = HudLayout.arrowFor(places, { layers }) :: HudLayout.Arrow
		expect(beside.turn).toBe(-90)
		expect(beside.box.right < build.left).toBe(true)
		expect(HudLayout.arrowFor(places, { layers, { left = 1100, top = 540, right = 1160, bottom = 580 } })).toBe(nil)
		-- A slot of the build bar has the one place.
		local slot = HudLayout.arrowPlaces({ left = 600, top = 510, right = 672, bottom = 590 }, 1280, 600)
		expect(HudLayout.arrowFor(slot, { { left = 500, top = 400, right = 800, bottom = 500 } })).toBe(nil)
	end)

	it("drops the guide's line clear of the card while the guide rings the card", function()
		for _, screen in SCREENS do
			local laid = lay(screen)
			local placed = HudLayout.place({
				compact = laid.compact,
				width = laid.width,
				height = laid.height,
				strip = laid.strip,
				order = true,
				guide = true,
				ringed = true,
				rush = false,
				building = false,
				touch = screen.touch,
				jump = laid.jump,
			})
			local order, guide = placed.order :: HudLayout.Rect, placed.guide :: HudLayout.Rect
			expect(guide.top - order.bottom).toBe(HudLayout.of(laid.compact).guide.clear)
			if not laid.compact then
				-- And the banner keeps clear of the guide's arrow, which comes at the card from the left.
				expect(placed.banner.right <= order.left - HudLayout.REGULAR.guide.pointer).toBe(true)
			end
		end
	end)

	it("keeps the Core Quest in sight as one slim line while building", function()
		for _, screen in SCREENS do
			local playing = place(screen, { order = true, guide = false, rush = false, building = false })
			local building, laid = place(screen, { order = true, guide = false, rush = false, building = true })
			local card, slim = playing.order :: HudLayout.Rect, building.order :: HudLayout.Rect
			if laid.compact then
				-- Tall enough for a thumb, and for the goal over its bar, and still less than the card.
				expect(slim.bottom - slim.top < card.bottom - card.top - 20).toBe(true)
			else
				expect(slim.bottom - slim.top < (card.bottom - card.top) / 2).toBe(true)
			end
			expect(slim.right).toBe(card.right)
			-- The bar is one short row along the bottom.
			local bar = building.bar :: HudLayout.Rect
			expect(bar.bottom - bar.top <= laid.height * 0.22).toBe(true)
			expect(bar.bottom <= laid.height).toBe(true)
		end
	end)

	it("makes the quest cards on a phone as wide as the goal needs, up to 46% of the screen", function()
		for _, screen in SCREENS do
			local laid = lay(screen)
			for _, needed in { 0, 150, 206, 230, 262, 300, 1000 } do
				local wide = HudLayout.cardWidth(laid.compact, laid.width, needed)
				if not laid.compact then
					-- Nothing changes off a phone, whatever the goal.
					expect(wide).toBe(HudLayout.REGULAR.order.width)
					continue
				end
				expect(wide <= laid.width * 0.46).toBe(true)
				expect(wide >= HudLayout.COMPACT.order.width).toBe(true)
				if needed <= laid.width * 0.46 - 1 then
					expect(wide >= needed).toBe(true)
				end
				local full = place(screen, { order = true, guide = true, rush = true, building = false, slim = needed })
				for _, card in { full.order :: HudLayout.Rect, full.rush :: HudLayout.Rect } do
					expect(math.abs(card.right - card.left - wide) < 0.001).toBe(true)
					for _, other in { full.cash, full.bag, full.gear, full.gauge } do
						expect(HudLayout.overlaps(card, other)).toBe(false)
					end
				end
				expect(
					TopRow.overlapping(
						HudLayout.placeChips(true, laid.width, full, chips(true)),
						HudLayout.obstacles(full)
					)
				).toBe(false)
				-- Both cards, the same width, clear of the cash and of the gear.
				local placed =
					place(screen, { order = true, guide = true, rush = true, building = true, slim = needed })
				local order, rush = placed.order :: HudLayout.Rect, placed.rush :: HudLayout.Rect
				expect(math.abs(order.right - order.left - wide) < 0.001).toBe(true)
				expect(math.abs(rush.left - order.left) < 0.001).toBe(true)
				expect(HudLayout.overlaps(rush, placed.cash)).toBe(false)
				expect(order.right < placed.gear.left).toBe(true)
				-- And the chips along the top and the banner still find room.
				local placedChips = HudLayout.placeChips(true, laid.width, placed, chips(true))
				expect(TopRow.overlapping(placedChips, HudLayout.obstacles(placed))).toBe(false)
				local banner = placed.banner
				expect(banner.right - banner.left >= 200).toBe(true)
				local others: { [string]: HudLayout.Rect } =
					{ order = order, rush = rush, cash = placed.cash, tools = placed.tools :: HudLayout.Rect }
				for name, rect in others do
					if HudLayout.overlaps(banner, rect) then
						error(`the banner covers the {name} on {screen.name}, with cards {wide} wide`)
					end
				end
			end
		end
	end)

	it("makes everything down the right edge of a phone big enough for a thumb", function()
		for _, screen in SCREENS do
			local laid = lay(screen)
			if not laid.compact then
				continue
			end
			local points = Scaling.compute(screen.width, screen.height, true).scale
			local look = HudLayout.COMPACT
			local sizes: { [string]: number } = {
				gear = look.gear,
				width = look.gauge.width,
				button = look.gauge.button,
				meter = look.gauge.meter,
				slim = look.order.slim,
				rim = look.layers.rim,
				layerWidth = look.layers.width,
				layerHeight = look.layers.height,
			}
			for name, size in sizes do
				if size * points < THUMB then
					error(`{name} is only {size * points} points on {screen.name}`)
				end
			end
			-- And there is the height for all of it, over the jump button.
			local placed = place(screen, EVERYTHING)
			local needed = look.gauge.button + look.gauge.gap + look.gauge.meter
			expect(placed.gauge.bottom - placed.gauge.top).toBe(needed)
			expect(placed.gauge.bottom <= (laid.jump :: HudLayout.Rect).top).toBe(true)
		end
	end)

	it("keeps a Sorter's and a Cargo Tube's choices clear of the tools and of Done on a phone", function()
		-- The outline of what is drawn, and the least of the world that is seen between two of them.
		local OUTLINE, SEEN = 4, 4
		for _, list in { SCREENS, MORE } do
			for _, screen in list do
				local placed, laid = place(screen, { order = true, guide = false, rush = false, building = true })
				local bar, tools = placed.bar :: HudLayout.Rect, placed.tools :: HudLayout.Rect
				local done = HudLayout.hammer(laid.compact, laid.width, laid.height, laid.jump)
				-- By touch it has no key on its corner, which that leaves room for.
				done.left = done.right - HudLayout.of(laid.compact).hammer
				done.top = done.bottom - HudLayout.of(laid.compact).hammer
				for _, isSorter in { true, false } do
					local wide, tall = PickerLayout.size(laid.compact, if isSorter then nil else #Visuals.channels)
					local shift = HudLayout.pickerShift(placed, done.left, wide, tall)
					if not laid.compact then
						-- Over the middle of the bar, as ever.
						expect(shift).toBe(0)
						continue
					end
					local middle, bottom = (bar.left + bar.right) / 2 + shift, bar.top - HudLayout.OVER_BAR
					local picker =
						{ left = middle - wide / 2, right = middle + wide / 2, top = bottom - tall, bottom = bottom }
					expect(picker.top >= 0).toBe(true)
					-- The Tube's eight colours nearly fill the room there is on one phone, and get as much at each end.
					local least = if screen.name == "a phone with a notch" and not isSorter then 0.8 else SEEN
					local others: { [string]: HudLayout.Rect } = { tools = tools, done = done }
					for name, other in others do
						local apart = math.max(
							picker.left - other.right,
							other.left - picker.right,
							picker.top - other.bottom,
							other.top - picker.bottom
						)
						local seen = (apart - 2 * OUTLINE) * laid.scale
						if seen < least then
							local whose = if isSorter then "a Sorter's" else "a Cargo Tube's"
							error(`only {seen} px between {whose} choices and {name} on {screen.name}`)
						end
					end
				end
				if laid.compact then
					-- And the tools are clear of the bag over them.
					local drawn = tools.top + HudLayout.COMPACT.bar.keyRoom
					expect((drawn - placed.bag.bottom - 2 * OUTLINE) * laid.scale >= 3).toBe(true)
				end
			end
		end
	end)

	it("opens the panel of layers beside its button on a phone, on the screen and towards the middle", function()
		for _, screen in SCREENS do
			local placed, laid = place(screen, EVERYTHING)
			local panel = placed.layers
			if not laid.compact then
				-- The layer buttons are always out.
				expect(panel).toBe(nil)
				continue
			end
			local at = panel :: HudLayout.Rect
			expect(at.right < placed.gauge.left).toBe(true)
			expect(at.top).toBe(placed.gauge.top)
			expect(at.left >= 0 and at.bottom <= laid.height).toBe(true)
			for _, other in { placed.gear, placed.gauge, placed.rail, laid.jump :: HudLayout.Rect } do
				expect(HudLayout.overlaps(at, other)).toBe(false)
			end
			-- The hammer stays in reach under it.
			expect(HudLayout.overlaps(at, HudLayout.hammer(true, laid.width, laid.height, laid.jump))).toBe(false)
		end
	end)

	it("slides the banner in without passing over the cards, the gear or the layer buttons", function()
		for _, screen in SCREENS do
			for _, shown in STATES do
				local placed, laid = place(screen, shown)
				local banner = placed.banner
				-- All the way it travels: from over the top of the screen down to where it stops.
				local path = { left = banner.left, top = -laid.height, right = banner.right, bottom = banner.bottom }
				local rects: { [string]: HudLayout.Rect? } =
					{ order = placed.order, rush = placed.rush, gear = placed.gear, gauge = placed.gauge }
				if not laid.compact then
					rects.guide = placed.guide
				end
				for name, rect in rects do
					if rect and HudLayout.overlaps(path, rect) then
						error(`the banner passes over the {name} on {screen.name}`)
					end
				end
			end
		end
	end)

	it("keeps words floating in the world from behind the cards and the guide's line", function()
		for _, screen in SCREENS do
			for _, shown in STATES do
				local placed, laid = place(screen, shown)
				local out = HudLayout.keepOut(placed, {
					compact = laid.compact,
					width = laid.width,
					height = laid.height,
					strip = laid.strip,
					building = shown.building,
					touch = screen.touch,
					jump = laid.jump,
				})
				local all: { HudLayout.Rect } = {}
				for _, rect in out do
					table.insert(all, rect)
				end
				for _, wanted in
					{ placed.order, placed.guide, placed.rush, placed.cash, placed.gauge } :: { HudLayout.Rect? }
				do
					if wanted and table.find(all, wanted) == nil then
						error(`a label can sit behind part of the HUD on {screen.name}`)
					end
				end
				-- And the strip along the top.
				expect(out.strip.bottom).toBe(laid.strip.height)
			end
		end
	end)

	-- Every rule there is for the pointers, at every size, with one, two and three of them in eight directions.
	it("keeps up to three pointers off every button, on their own side and out of the middle", function()
		local ways = {}
		for step = 0, 7 do
			table.insert(ways, { x = math.cos(math.rad(step * 45)), y = math.sin(math.rad(step * 45)) })
		end
		local function check(screen: Screen, building: boolean, rush: boolean, banner: boolean)
			local shown = { order = true, guide = true, rush = rush, building = building }
			local placed, laid = place(screen, shown)
			local width, height = laid.width, laid.height
			local chipsAt = HudLayout.placeChips(laid.compact, width, placed, chips(laid.compact))
			local hammer = HudLayout.hammer(laid.compact, width, height, laid.jump)
			local now: EdgeAim.Now = {
				width = width,
				height = height,
				building = building,
				chips = TopRow.bottom(chipsAt),
				banner = if banner then placed.banner else nil,
				guideWidth = LINE,
				buttons = if building and laid.jump then { left = hammer.left, top = placed.lane.bottom } else nil,
			}
			local where = `{screen.name}, Build {building}, Rush {rush}, banner {banner}`
			-- Everything but the guide's line, which its own arrow may go over.
			local solid: { [string]: HudLayout.Rect } = HudLayout.rects(placed)
			if banner then
				solid.banner = placed.banner
			end
			local line = placed.guide :: HudLayout.Rect
			local words = { left = line.right - LINE, top = line.top, right = line.right, bottom = line.bottom }
			if building then
				solid.rail = nil :: any
			end
			-- The Build button, or the buttons for building by touch, and the jump button.
			if laid.jump or not building then
				solid.corner = { left = hammer.left, top = placed.lane.bottom, right = width, bottom = height }
			end
			for id, chip in chipsAt do
				solid[id] = { left = chip.x, top = chip.y, right = chip.x + chip.width, bottom = chip.y + chip.height }
			end

			local function put(
				way: { x: number, y: number },
				pointer: Pointer,
				before: { EdgeAim.Taken }
			): EdgeAim.Taken?
				now.taken = if pointer == ARROW then nil else before
				local at = EdgeAim.place(way, EdgeAim.clearOf(placed, now, pointer.gap, pointer.half))
				if at == nil then
					return nil
				end
				local half = pointer.half
				local box = { left = at.x - half, top = at.y - half, right = at.x + half, bottom = at.y + half }
				local function wrong(what: string)
					error(`a pointer to {way.x}, {way.y} at {at.x}, {at.y}, with {#before} before it, {what}: {where}`)
				end
				if box.left < 0 or box.right > width or box.top < 0 or box.bottom > height then
					wrong("is off the screen")
				end
				for name, rect in solid do
					if HudLayout.overlaps(box, rect) then
						wrong(`covers the {name}`)
					end
				end
				if pointer == BADGE and HudLayout.overlaps(box, words) then
					wrong("is hidden behind the guide's line")
				end
				for _, other in before do
					if
						math.abs(other.x - at.x) < other.half + half
						and math.abs(other.y - at.y) < other.half + half
					then
						wrong("is on another one")
					end
				end
				if way.x < -0.01 and at.x > width / 2 + 0.01 or way.x > 0.01 and at.x < width / 2 - 0.01 then
					wrong("is on the wrong side")
				end
				local lowest = math.max(height * 0.35, (now.chips :: number) + pointer.gap + 2 * half)
				if at.side ~= "top" and box.right > width / 4 and box.left < width * 3 / 4 then
					wrong("is in the middle")
				elseif at.side == "top" and box.bottom > lowest + 0.01 then
					wrong("is too far down from the top")
				end
				local all = table.clone(before)
				table.insert(all, { x = at.x, y = at.y, half = half, side = at.side })
				if #all > 2 then
					wrong("is one too many")
				end
				return all[#all]
			end

			-- The arrow in each direction, at the Build button instead, or not up.
			local firsts: { EdgeAim.Taken | false } = { false }
			table.insert(firsts, { x = (hammer.left + hammer.right) / 2, y = hammer.top - 38, half = 38 })
			for _, way in ways do
				local arrow = put(way, ARROW, {})
				if arrow then
					table.insert(firsts, arrow)
				elseif not building and not (banner and screen.height <= 650 and way.y < -0.01) then
					-- Up on a phone it waits until the banner has gone.
					error(`the arrow to {way.x}, {way.y} has no place on {where}`)
				end
			end
			for _, arrow in firsts do
				for _, first in ways do
					local before: { EdgeAim.Taken } = if arrow then { arrow :: EdgeAim.Taken } else {}
					local badge = put(first, BADGE, before)
					if badge then
						table.insert(before, badge)
					end
					for _, second in ways do
						put(second, BADGE, before)
					end
				end
			end
		end
		for _, list in { SCREENS, MORE } do
			for _, screen in list do
				for _, building in { false, true } do
					for _, rush in { false, true } do
						check(screen, building, rush, false)
						check(screen, building, rush, true)
					end
				end
			end
		end
	end)

	it("has room for the arrow at a side with a Rush card up, and for a second pointer at the other", function()
		for _, list in { SCREENS, MORE } do
			for _, screen in list do
				local placed, laid = place(screen, EVERYTHING)
				local now: EdgeAim.Now =
					{ width = laid.width, height = laid.height, building = false, guideWidth = LINE }
				for _, x in { -1, 1 } do
					now.taken = {}
					local arrow = EdgeAim.place({ x = x, y = 0 }, EdgeAim.clearOf(placed, now, ARROW.gap, ARROW.half))
					expect(arrow ~= nil).toBe(true)
					local at = arrow :: EdgeAim.Placed
					now.taken = { { x = at.x, y = at.y, half = ARROW.half, side = at.side } }
					local free = EdgeAim.clearOf(placed, now, BADGE.gap, BADGE.half)
					expect(EdgeAim.place({ x = -x, y = 0 }, free) ~= nil).toBe(true)
					expect(EdgeAim.place({ x = x, y = 0.1 }, free)).toBe(nil)
				end
			end
		end
	end)

	it("keeps a pointer on its side while a banner is up, off the quest card and the guide's line", function()
		for _, list in { SCREENS, MORE } do
			for _, screen in list do
				local placed, laid = place(screen, EVERYTHING)
				for _, pointer in { ARROW, BADGE } do
					local free = EdgeAim.clearOf(placed, {
						width = laid.width,
						height = laid.height,
						building = false,
						banner = placed.banner,
						guideWidth = LINE,
					}, pointer.gap, pointer.half)
					-- 20 degrees left of straight up.
					local at = EdgeAim.place({ x = -math.sin(math.rad(20)), y = -math.cos(math.rad(20)) }, free)
					if at == nil then
						-- A phone has no room under the banner: it waits until that has gone.
						expect(screen.height <= 650).toBe(true)
						continue
					end
					local spot = at :: EdgeAim.Placed
					expect(spot.x < laid.width / 2).toBe(true)
					local line = placed.guide :: HudLayout.Rect
					expect(spot.x + pointer.half <= line.right - LINE).toBe(true)
				end
			end
		end
	end)

	it("keeps them clear of a phone's open panel of layers too, whichever way they point", function()
		for _, list in { SCREENS, MORE } do
			for _, screen in list do
				for _, rush in { false, true } do
					local placed, laid = place(screen, { order = true, guide = false, rush = rush, building = false })
					local panel = placed.layers
					if panel == nil then
						continue
					end
					for _, pointer in { ARROW, BADGE } do
						local free = EdgeAim.clearOf(placed, {
							width = laid.width,
							height = laid.height,
							building = false,
							up = { panel },
							taken = if pointer == ARROW then nil else {},
						}, pointer.gap, pointer.half)
						local size = 2 * pointer.half
						for degrees = 0, 355, 5 do
							local way = { x = math.cos(math.rad(degrees)), y = math.sin(math.rad(degrees)) }
							local at = EdgeAim.place(way, free)
							if at and EdgeAim.isOver(panel, at.x, at.y, size, size) then
								error(`a pointer at ({at.x}, {at.y}) is over the open layers on {screen.name}`)
							elseif at == nil and way.x < -0.01 then
								-- The panel is on the right: only there may a pointer have to wait until it is shut.
								error(`no room for a pointer to {degrees} beside the open layers on {screen.name}`)
							end
						end
					end
				end
			end
		end
	end)

	it("makes room in the event chip for its Home button, clear of the time before it", function()
		for _, compact in { false, true } do
			local h = HudLayout.of(compact).chip
			local widths = { h * 0.82, 120 }
			local word = h * 1.2
			local without = HudLayout.chipWidth(h, widths)
			local with = HudLayout.chipWidth(h, widths, word)
			-- The button itself, its usual gap, and the extra room before it.
			local button = HudLayout.chipButton(h, word)
			expect(button >= word + h * 0.5).toBe(true)
			expect(with - without >= button + h * (HudLayout.CHIP.gap + HudLayout.CHIP.buttonGap) - 1).toBe(true)
		end
	end)

	it("keeps the event chip and its Home button clear of the chips beside it and the cards, up top", function()
		for _, screen in SCREENS do
			local placed, laid = place(screen, EVERYTHING)
			local h = HudLayout.of(laid.compact).chip
			local word = h * 1.25
			local items = chips(laid.compact)
			-- At the Top Level with no event on: the clock, "Next event in 9:59" and Home.
			items[1] = {
				id = "event",
				forms = {
					{ width = HudLayout.chipWidth(h, { h * 0.82, h * 0.5 * 9 }, word), height = h },
					{ width = HudLayout.chipWidth(h, { h * 0.82, h * 0.5 * 2.4 }, word), height = h },
					{ width = HudLayout.chipWidth(h, { h * 0.82 }, word), height = h },
				},
			}
			local placedChips = HudLayout.placeChips(laid.compact, laid.width, placed, items)
			local boxes: { [string]: HudLayout.Rect } = {}
			for id, chip in placedChips do
				boxes[id] = { left = chip.x, top = chip.y, right = chip.x + chip.width, bottom = chip.y + chip.height }
			end
			for id, box in boxes do
				for other, otherBox in boxes do
					if id < other and HudLayout.overlaps(box, otherBox) then
						error(`the {id} chip overlaps the {other} chip on {screen.name}`)
					end
				end
				for _, obstacle in HudLayout.obstacles(placed) do
					if HudLayout.overlaps(box, obstacle) then
						error(`the {id} chip overlaps the HUD on {screen.name}`)
					end
				end
			end
		end
	end)

	it("puts the building slots in the middle of the screen, with the tools apart from them", function()
		for _, screen in SCREENS do
			local placed, laid = place(screen, { order = true, guide = false, rush = false, building = true })
			local bar, tools = placed.bar :: HudLayout.Rect, placed.tools :: HudLayout.Rect
			local look = HudLayout.of(laid.compact)
			-- In the middle by themselves, but for the shift that keeps a phone's slots clear of its jump buttons.
			expect(math.abs((bar.left + bar.right) / 2 - (laid.width / 2 + look.centreShift)) < 0.5).toBe(true)
			expect(math.abs(bar.right - bar.left - HudLayout.barWidth(laid.compact)) < 0.01).toBe(true)
			if HudLayout.overlaps(bar, tools) then
				error(`the tools cover the slots on {screen.name}`)
			end
			if screen.touch then
				expect(HudLayout.leftTools(placed) ~= nil).toBe(true)
			else
				-- In the bottom-right corner, clear of the layer buttons above them.
				expect(tools.right).toBe(laid.width - look.margin)
				expect(placed.gauge.bottom <= tools.top).toBe(true)
			end
		end
	end)
end)
