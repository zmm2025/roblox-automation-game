--!strict
-- Where the HUD puts everything: nothing persistent overlaps anything else on any screen it is meant for, the middle
-- of the screen stays clear, and whatever stays up in the top centre ends within the top 12% of the screen (18% on a
-- phone).

local EdgeAim = require("../../../src/client/ui/EdgeAim")
local HudLayout = require("../../../src/client/ui/HudLayout")
local NoticeLane = require("../../../src/client/ui/NoticeLane")
local Scaling = require("../../../src/client/ui/Scaling")
local TopRow = require("../../../src/client/ui/TopRow")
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
	-- Less the notch, on both sides, and the bar along the foot, as the HUD has it there.
	{ name = "a phone with a notch", width = 750, height = 369, touch = true },
	{ name = "a big phone with a notch", width = 814, height = 409, touch = true },
	{ name = "a wide, short phone", width = 800, height = 360, touch = true },
	{ name = "an ultrawide monitor", width = 3440, height = 1440, touch = false },
}

type Laid = {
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

type Shown = { order: boolean, guide: boolean, rush: boolean, building: boolean, ringed: boolean? }

local function place(screen: Screen, shown: Shown): (HudLayout.Placed, Laid)
	local laid = lay(screen)
	local placed = HudLayout.place({
		compact = laid.compact,
		width = laid.width,
		height = laid.height,
		strip = laid.strip,
		order = shown.order,
		guide = shown.guide,
		ringed = shown.ringed,
		rush = shown.rush,
		building = shown.building,
		touch = screen.touch,
		jump = laid.jump,
		railButtons = 4,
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

-- The same at a Claim, where the guide rings the quest card.
local CLAIMS: { Shown } = {
	{ order = true, guide = true, rush = false, building = false, ringed = true },
	{ order = true, guide = true, rush = true, building = false, ringed = true },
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

-- The pointers at the edge of the screen: the badges, and the guide's arrow, which is bigger.
type Pointer = { half: number, gap: number }
local BADGE: Pointer, ARROW: Pointer = { half = 29, gap = 18 }, { half = 38, gap = 12 }
-- How wide the guide's line is with some words in it, on a phone.
local LINE = 235

local function freeFor(placed: HudLayout.Placed, laid: Laid, shown: Shown, pointer: Pointer): EdgeAim.Free
	local buttons: { left: number, top: number }? = nil
	if shown.building and laid.jump then
		local hammer = HudLayout.hammer(laid.compact, laid.width, laid.height, laid.jump)
		buttons = { left = hammer.left, top = placed.lane.bottom }
	end
	return EdgeAim.clearOf(placed, {
		width = laid.width,
		height = laid.height,
		building = shown.building,
		chips = TopRow.bottom(HudLayout.placeChips(laid.compact, laid.width, placed, chips(laid.compact))),
		guideWidth = LINE,
		buttons = buttons,
	}, pointer.gap, pointer.half)
end

local function wayOf(degrees: number): { x: number, y: number }
	return { x = math.cos(math.rad(degrees)), y = math.sin(math.rad(degrees)) }
end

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
					-- On a phone it may go over the guide's line, which leaves it too little room.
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
			expect(slim.bottom - slim.top < (card.bottom - card.top) / 2).toBe(true)
			expect(slim.right).toBe(card.right)
			-- The bar is one short row along the bottom.
			local bar = building.bar :: HudLayout.Rect
			expect(bar.bottom - bar.top <= laid.height * 0.22).toBe(true)
			expect(bar.bottom <= laid.height).toBe(true)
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
				local out = HudLayout.keepOut(placed, laid.width, laid.strip, shown.building)
				for _, wanted in
					{ placed.order, placed.guide, placed.rush, placed.cash, placed.gauge } :: { HudLayout.Rect? }
				do
					if wanted and table.find(out, wanted) == nil then
						error(`a label can sit behind part of the HUD on {screen.name}`)
					end
				end
				-- And the strip along the top.
				expect(out[1].bottom).toBe(laid.strip.height)
			end
		end
	end)

	it("keeps the pointers at the edge of the screen clear of the HUD, whichever way they point", function()
		for _, screen in SCREENS do
			for _, list in { STATES, CLAIMS } do
				for _, shown in list do
					for _, pointer in { BADGE, ARROW } do
						local half = pointer.half
						local placed, laid = place(screen, shown)
						local free = freeFor(placed, laid, shown, pointer)
						local rects: { [string]: HudLayout.Rect? } = HudLayout.rects(placed)
						local line = placed.guide
						if line then
							rects.guide =
								{ left = line.right - LINE, top = line.top, right = line.right, bottom = line.bottom }
						end
						if shown.building then
							rects.rail = nil
							if laid.compact then
								-- There is no room at the right for a pointer then, so it may go over what is only read.
								rects.guide, rects.rush = nil, nil
								-- And its room, which has its bob in it, may reach 10 over the foot of the quest card.
								local order = rects.order
								if order then
									rects.order = {
										left = order.left,
										top = order.top,
										right = order.right,
										bottom = order.bottom - 10,
									}
								end
							end
						end
						for id, chip in HudLayout.placeChips(laid.compact, laid.width, placed, chips(laid.compact)) do
							rects[`{id} chip`] = {
								left = chip.x,
								top = chip.y,
								right = chip.x + chip.width,
								bottom = chip.y + chip.height,
							}
						end
						local corner = HudLayout.hammer(laid.compact, laid.width, laid.height, laid.jump)
						rects.corner =
							{ left = corner.left, top = placed.lane.bottom, right = laid.width, bottom = laid.height }
						for angle = 0, 359 do
							local at = EdgeAim.place(wayOf(angle), free)
							local badge =
								{ left = at.x - half, top = at.y - half, right = at.x + half, bottom = at.y + half }
							for name, rect in rects do
								if rect and HudLayout.overlaps(badge, rect) then
									error(`a pointer at ({at.x}, {at.y}), {angle}, covers the {name} on {screen.name}`)
								end
							end
							expect(badge.left >= 0 and badge.right <= laid.width).toBe(true)
							expect(badge.top >= 0 and badge.bottom <= laid.height).toBe(true)
						end
					end
				end
			end
		end
	end)

	it("keeps a pointer to something above off the character's head", function()
		for _, screen in SCREENS do
			for _, shown in STATES do
				local placed, laid = place(screen, shown)
				local free = EdgeAim.clearOf(
					placed,
					{ width = laid.width, height = laid.height, building = shown.building },
					18,
					29
				)
				local at = EdgeAim.place({ x = 0, y = -1 }, free)
				-- Just under the row of chips: the character's head is about 35% down.
				if at.y + 29 > laid.height * 0.35 then
					error(`the pointer reaches {(at.y + 29) / laid.height} of the way down {screen.name}`)
				end
			end
		end
	end)

	it("keeps a pointer at a side in the outer quarter of the screen, and one at the top off the character", function()
		for _, screen in SCREENS do
			for _, list in { STATES, CLAIMS } do
				for _, shown in list do
					local placed, laid = place(screen, shown)
					for _, pointer in { BADGE, ARROW } do
						local free = freeFor(placed, laid, shown, pointer)
						for angle = 0, 359 do
							local at = EdgeAim.place(wayOf(angle), free)
							local left, right = (at.x - pointer.half) / laid.width, (at.x + pointer.half) / laid.width
							local isOut = if at.side == "top"
								then right < 1 / 3 or left > 2 / 3 or (at.y + pointer.half) / laid.height < 0.45
								elseif at.side == "left" then right <= 0.25
								else left >= 0.75
							if not isOut then
								error(
									`a pointer at the {at.side}, {angle}, is from {left} to {right} of the way across`
										.. ` {screen.name}, at {at.y / laid.height} of its height`
								)
							end
						end
					end
				end
			end
		end
	end)

	it("never puts another pointer on the guide's arrow, at a Claim or at the edge", function()
		-- Each is as good as round.
		local apart = ARROW.half + BADGE.half
		local function check(at: { x: number, y: number }, arrow: { x: number, y: number }, where: string)
			if math.sqrt((at.x - arrow.x) ^ 2 + (at.y - arrow.y) ^ 2) < apart - 1e-6 then
				error(`the badge at ({at.x}, {at.y}) is on the arrow at ({arrow.x}, {arrow.y}), {where}`)
			end
		end
		for _, screen in SCREENS do
			for _, shown in CLAIMS do
				local placed, laid = place(screen, shown)
				local card = placed.order :: HudLayout.Rect
				-- It stands left of the card, half way down it.
				local reach = HudLayout.of(laid.compact).guide.pointer
				local arrow = { x = card.left - reach / 2, y = (card.top + card.bottom) / 2 }
				local free = freeFor(placed, laid, shown, BADGE)
				for angle = 0, 359 do
					check(EdgeAim.place(wayOf(angle), free), arrow, `{angle}, at a Claim on {screen.name}`)
				end
			end
			for _, shown in STATES do
				local placed, laid = place(screen, shown)
				local free, arrows = freeFor(placed, laid, shown, BADGE), freeFor(placed, laid, shown, ARROW)
				for towards = 0, 350, 10 do
					local arrow = EdgeAim.place(wayOf(towards), arrows)
					for angle = 0, 350, 10 do
						local first = EdgeAim.place(wayOf(angle), free)
						local at = EdgeAim.clear(first, free, { arrow }, 2 * BADGE.half + BADGE.gap)
						check(at, arrow, `{angle} with the arrow at {towards}, on {screen.name}`)
						if first.side ~= "top" then
							local out = if first.side == "left" then at.x else laid.width - at.x
							if out + BADGE.half > laid.width * 0.25 + 1e-6 then
								error(`the badge moved in to {at.x / laid.width}, {angle}, on {screen.name}`)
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
