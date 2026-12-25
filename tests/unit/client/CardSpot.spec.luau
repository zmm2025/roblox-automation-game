--!strict
-- Where the card that says what something is goes: never over the HUD, on any screen the HUD is meant for, while
-- building and while not.

local CardSpot = require("../../../src/client/ui/CardSpot")
local HudLayout = require("../../../src/client/ui/HudLayout")
local PickerLayout = require("../../../src/client/ui/hud/PickerLayout")
local Scaling = require("../../../src/client/ui/Scaling")
local Visuals = require("../../../src/shared/content/Visuals")
local harness = require("../../harness")

type Point = CardSpot.Point

local describe, it, expect = harness.describe, harness.it, harness.expect

type Screen = { name: string, width: number, height: number, touch: boolean }

-- Roblox's top bar, as measured in Studio.
local ROBLOX_BUTTONS, TOP_BAR = 164, 58

local SCREENS: { Screen } = {
	{ name = "the owner's Studio viewport", width = 1528, height = 546, touch = false },
	{ name = "a Studio capture", width = 1350, height = 692, touch = false },
	{ name = "1080p", width = 1920, height = 1080, touch = false },
	{ name = "a laptop", width = 1366, height = 768, touch = false },
	{ name = "720p", width = 1280, height = 720, touch = false },
	{ name = "a tablet", width = 1180, height = 820, touch = true },
	{ name = "a phone", width = 844, height = 390, touch = true },
	{ name = "a small phone", width = 667, height = 375, touch = true },
	{ name = "a wide phone with a short screen", width = 780, height = 360, touch = true },
}

-- The notice lane's width: see hud/Lane.
local LANE = { regular = 330, compact = 220 }
-- The card at its tallest while building (a part with every line), and a card for something pointed at, both as drawn:
-- 0.7 times as big on a phone. See hud/InspectCard.
local PART = { x = 300, y = 236 }
local POINTED = { x = 300, y = 130 }
-- The tallest for something pointed at: a Crafter's, with its two inputs one under the other and an Upgrade button.
local CRAFTER = { x = 300, y = 218 }
-- A picked Sorter's or Cargo Tube's on a phone: its name, its Level and its rate (Facts.brief).
local BRIEF = { x = 260, y = 58 }
-- An ore rock's card, the shortest.
local SHORT = { x = 300, y = 84 }
local COMPACT = 0.7

-- `cardWidth` is how wide the quest cards have to be for their goals: see HudLayout.
local function hudFor(screen: Screen, building: boolean, cardWidth: number?): CardSpot.Hud
	local scaling = Scaling.compute(screen.width, screen.height, screen.touch)
	local scale = scaling.scale
	local width, height = screen.width / scale, screen.height / scale
	-- Roblox's jump button by touch: 70 pixels on a phone and 120 on a tablet, in the bottom right corner.
	local jump: HudLayout.Rect? = nil
	if screen.touch then
		local size = if screen.height < 600 then 70 else 120
		local right, bottom = screen.width - (if screen.height < 600 then 25 else 50), screen.height - 20
		jump = {
			left = (right - size) / scale,
			top = (bottom - size) / scale,
			right = right / scale,
			bottom = bottom / scale,
		}
	end
	local placed = HudLayout.place({
		compact = scaling.compact,
		width = width,
		height = height,
		strip = { left = ROBLOX_BUTTONS / scale, right = width, height = TOP_BAR / scale },
		order = true,
		guide = true,
		rush = true,
		building = building,
		touch = screen.touch,
		jump = jump,
		railButtons = HudLayout.RAIL,
		cardWidth = cardWidth,
	})
	return {
		placed = placed,
		screen = { x = width, y = height },
		compact = scaling.compact,
		jump = jump,
		laneWidth = if scaling.compact then LANE.compact else LANE.regular,
	}
end

-- The game's buttons in the bottom-right corner, as build/Inspect has them in `extra`.
local function cornerOf(hud: CardSpot.Hud, building: boolean, touch: boolean, holding: boolean): { HudLayout.Rect }
	local out: { HudLayout.Rect } = {}
	for _, button in
		HudLayout.cornerButtons({
			compact = hud.compact,
			width = hud.screen.x,
			height = hud.screen.y,
			building = building,
			touch = touch,
			jump = hud.jump,
			holding = holding,
		})
	do
		table.insert(out, button)
	end
	return out
end

local function sizeOf(hud: CardSpot.Hud, size: Point): Point
	return if hud.laneWidth == LANE.compact then { x = size.x * COMPACT, y = size.y * COMPACT } else size
end

-- What the card at a spot covers, by name.
local function coveredBy(hud: CardSpot.Hud, spot: CardSpot.Spot, size: Point): { string }
	local card = { left = spot.left, top = spot.top, right = spot.left + size.x, bottom = spot.top + size.y }
	local names = {}
	local named: { [string]: HudLayout.Rect? } = HudLayout.rects(hud.placed)
	named.banner = hud.placed.banner
	named.guide = hud.placed.guide
	local look = HudLayout.of(hud.compact)
	if hud.jump == nil then
		local x, y = hud.screen.x - look.margin, hud.screen.y - look.margin
		named.hammer = { left = x - look.hammer, top = y - look.hammer, right = x, bottom = y }
	end
	-- The menu slides away while building.
	if hud.placed.bar then
		named.rail = nil
	end
	for name, one in named do
		if one and HudLayout.overlaps(card, one) then
			table.insert(names, name)
		end
	end
	table.sort(names)
	return names
end

local function onScreen(hud: CardSpot.Hud, spot: CardSpot.Spot, size: Point): boolean
	return spot.left >= 0 and spot.top >= 0 and spot.left + size.x <= hud.screen.x and spot.top + size.y <= hud.screen.y
end

describe("CardSpot", function()
	for _, screen in SCREENS do
		it(`keeps the part card clear of the HUD while building, on {screen.name}`, function()
			local hud = hudFor(screen, true)
			hud.extra = cornerOf(hud, true, screen.touch, true)
			local size = sizeOf(hud, PART)
			local spot = CardSpot.building(hud, size)
			expect(table.concat(coveredBy(hud, spot, size), ", ")).toBe("")
			expect(onScreen(hud, spot, size)).toBe(true)
		end)

		it(`keeps the card of a picked Sorter or Cargo Tube off its picker, on {screen.name}`, function()
			-- With short goals on the quest cards, and with the longest there can be.
			for _, cardWidth in { 0, 1000 } do
				local hud = hudFor(screen, true, cardWidth)
				hud.extra = cornerOf(hud, true, screen.touch, false)
				local done = HudLayout.hammer(hud.compact, hud.screen.x, hud.screen.y, hud.jump)
				for _, isSorter in { true, false } do
					local picker = HudLayout.picker(
						hud.placed,
						done.right - HudLayout.of(hud.compact).hammer,
						PickerLayout.size(hud.compact, if isSorter then nil else #Visuals.channels)
					) :: HudLayout.Rect
					hud.picker = picker
					-- On a bigger screen the card says all it has to.
					local size = sizeOf(hud, if hud.compact then BRIEF else { x = 300, y = 91 })
					local spot = CardSpot.building(hud, size)
					local card =
						{ left = spot.left, top = spot.top, right = spot.left + size.x, bottom = spot.top + size.y }
					expect(HudLayout.overlaps(card, picker)).toBe(false)
					expect(onScreen(hud, spot, size)).toBe(true)
					-- The banner's place is empty but for a few seconds, and the card steps aside for one then.
					local covers = {}
					for _, name in coveredBy(hud, spot, size) do
						if name ~= "banner" then
							table.insert(covers, name)
						end
					end
					expect(table.concat(covers, ", ")).toBe("")
				end
			end
		end)

		if screen.touch and screen.height < 600 then
			it(`says so when a notice leaves a picked building's card no room, on {screen.name}`, function()
				for _, cardWidth in { 0, 1000 } do
					local hud = hudFor(screen, true, cardWidth)
					local done = HudLayout.hammer(hud.compact, hud.screen.x, hud.screen.y, hud.jump)
					for _, isSorter in { true, false } do
						local picker = HudLayout.picker(
							hud.placed,
							done.right - HudLayout.of(hud.compact).hammer,
							PickerLayout.size(hud.compact, if isSorter then nil else #Visuals.channels)
						) :: HudLayout.Rect
						hud.picker = picker
						-- From a low toast to a card taller than any there is.
						for _, tall in { 28, 42, 68, 100, 140 } do
							local middle = (picker.left + picker.right) / 2
							local notice = {
								left = middle - 147,
								top = picker.top - 4 - tall,
								right = middle + 147,
								bottom = picker.top - 4,
							}
							hud.extra = cornerOf(hud, true, true, false)
							table.insert(hud.extra :: { HudLayout.Rect }, notice)
							local size = sizeOf(hud, BRIEF)
							local spot = CardSpot.building(hud, size)
							local card = {
								left = spot.left,
								top = spot.top,
								right = spot.left + size.x,
								bottom = spot.top + size.y,
							}
							local isOver = HudLayout.overlaps(card, picker) or HudLayout.overlaps(card, notice)
							for _, name in coveredBy(hud, spot, size) do
								isOver = isOver or name ~= "banner"
							end
							expect(spot.over == true).toBe(isOver)
						end
					end
				end
			end)

			it(`keeps the part card off the ghost and on the screen while building, on {screen.name}`, function()
				local hud = hudFor(screen, true)
				hud.extra = cornerOf(hud, true, true, true)
				local size = sizeOf(hud, PART)
				local middle = { x = hud.screen.x / 2, y = hud.screen.y / 2 }
				-- A Forge's ghost, with a cell round it, in the middle where a touch aims, and where a tap may pin one: low,
				-- left of the middle, and right, by the cards.
				for _, at in
					{
						middle,
						{ x = hud.screen.x * 0.35, y = hud.screen.y * 0.65 },
						{ x = hud.screen.x * 0.62, y = hud.screen.y * 0.4 },
						{ x = hud.screen.x * 0.3, y = hud.screen.y * 0.4 },
					}
				do
					local ghost = { left = at.x - 60, top = at.y - 50, right = at.x + 60, bottom = at.y + 50 }
					local spot = CardSpot.building(hud, size, ghost)
					local card =
						{ left = spot.left, top = spot.top, right = spot.left + size.x, bottom = spot.top + size.y }
					expect(HudLayout.overlaps(card, ghost)).toBe(false)
					expect(onScreen(hud, spot, size)).toBe(true)
				end
			end)

			it(`keeps the part card off the middle of a ghost too big to clear, on {screen.name}`, function()
				local hud = hudFor(screen, true)
				hud.extra = cornerOf(hud, true, true, true)
				local size = sizeOf(hud, PART)
				local middle = { x = hud.screen.x / 2, y = hud.screen.y / 2 }
				-- A 3 by 3 machine close to the camera, or a long belt drag, with its ring.
				for _, ghostSize in { { x = 320, y = 200 }, { x = 420, y = 260 } } do
					local ghost = {
						left = middle.x - ghostSize.x / 2,
						top = middle.y - ghostSize.y / 2,
						right = middle.x + ghostSize.x / 2,
						bottom = middle.y + ghostSize.y / 2,
					}
					local spot = CardSpot.building(hud, size, ghost)
					local card =
						{ left = spot.left, top = spot.top, right = spot.left + size.x, bottom = spot.top + size.y }
					local centre =
						{ left = middle.x - 30, top = middle.y - 30, right = middle.x + 30, bottom = middle.y + 30 }
					expect(HudLayout.overlaps(card, centre)).toBe(false)
					expect(onScreen(hud, spot, size)).toBe(true)
				end
			end)

			it(`moves the part card clear of the guide's arrow at a slot, or leaves it, on {screen.name}`, function()
				local hud = hudFor(screen, true)
				-- A Forge's card, as Studio drew it on the smallest phone, in design pixels.
				local size = { x = 212, y = 127 }
				local bar = hud.placed.bar :: HudLayout.Rect
				local look = HudLayout.of(hud.compact).bar
				local plain = CardSpot.building(hud, size)
				local moves = 0
				for index = 1, HudLayout.SLOTS do
					local left = bar.left + (index - 1) * (look.slot + look.slotGap)
					local slot = {
						left = left,
						top = bar.bottom - look.slotHeight,
						right = left + look.slot,
						bottom = bar.bottom,
					}
					local arrow = HudLayout.arrowPlaces(slot, hud.screen.x, hud.screen.y)[1].box
					hud.arrow = arrow
					local spot = CardSpot.building(hud, size)
					local card =
						{ left = spot.left, top = spot.top, right = spot.left + size.x, bottom = spot.top + size.y }
					expect(onScreen(hud, spot, size)).toBe(true)
					if HudLayout.overlaps(card, arrow) then
						-- No room for both: it stays where it was, and the arrow isn't drawn.
						expect(spot).toEqual(plain)
					elseif spot.left ~= plain.left or spot.top ~= plain.top then
						moves += 1
						expect(table.concat(coveredBy(hud, spot, size), ", ")).toBe("")
					end
				end
				expect(moves > 0).toBe(true)
			end)

			it(
				`keeps the part card off the build bar beside a big ghost close to the camera, on {screen.name}`,
				function()
					local hud = hudFor(screen, true)
					-- The Drill's card as Studio drew it on that phone, in design pixels.
					local size = { x = 210, y = 104 }
					local w, h = hud.screen.x, hud.screen.y
					-- As seen in Studio at 780 by 360: a Drill's ghost from the camera's nose fills the middle and the right.
					local ghost = { left = w * 0.36, top = 0, right = w * 0.74, bottom = h * 0.9 }
					local spot = CardSpot.building(hud, size, ghost)
					local card =
						{ left = spot.left, top = spot.top, right = spot.left + size.x, bottom = spot.top + size.y }
					expect(HudLayout.overlaps(card, hud.placed.bar :: any)).toBe(false)
					expect(onScreen(hud, spot, size)).toBe(true)
				end
			)
		end

		it(`keeps a card beside something clear of the HUD and of the thing, on {screen.name}`, function()
			local hud = hudFor(screen, false)
			local banner = hud.placed.banner
			-- The middle of the screen, just under the banner, where an event's banner drops in over a vein, low down, and
			-- in the bottom-right corner by the hammer, and past it, for a rock that is mostly off the screen.
			for _, point in
				{
					{ x = hud.screen.x / 2, y = hud.screen.y / 2 },
					{ x = (banner.left + banner.right) / 2, y = banner.bottom + 20 },
					{ x = hud.screen.x * 0.4, y = hud.screen.y * 0.7 },
					{ x = hud.screen.x * 0.88, y = hud.screen.y * 0.92 },
					{ x = hud.screen.x + 40, y = hud.screen.y - 10 },
				}
			do
				for _, card in { CRAFTER, POINTED, SHORT } do
					local size = sizeOf(hud, card)
					local spot = CardSpot.beside(hud, size, point)
					expect(table.concat(coveredBy(hud, spot, size), ", ")).toBe("")
					expect(onScreen(hud, spot, size)).toBe(true)
					local inside = point.x >= spot.left
						and point.x <= spot.left + size.x
						and point.y >= spot.top
						and point.y <= spot.top + size.y
					expect(inside).toBe(false)
				end
			end
		end)
	end

	it("keeps the card by the pointer at the same offset across the screen, sliding along at the edges", function()
		for _, screen in SCREENS do
			local hud = hudFor(screen, false)
			local size = sizeOf(hud, POINTED)
			local middle = { x = hud.screen.x / 2, y = hud.screen.y / 2 }
			local spot = CardSpot.pointer(hud, size, middle)
			expect(spot.left - middle.x).toBe(CardSpot.POINTER.x)
			expect(spot.top - middle.y).toBe(CardSpot.POINTER.y)
			-- Near the right and bottom edges it slides back on, still to the right of and below where it can be.
			local corner = { x = hud.screen.x - 10, y = hud.screen.y - 10 }
			local slid = CardSpot.pointer(hud, size, corner)
			expect(slid.left + size.x <= hud.screen.x).toBe(true)
			expect(slid.top + size.y <= hud.screen.y).toBe(true)
			-- Moving across the screen, it moves with the pointer and never jumps to its other side.
			local last = CardSpot.pointer(hud, size, { x = 20, y = middle.y })
			for x = 40, hud.screen.x, 20 do
				local next = CardSpot.pointer(hud, size, { x = x, y = middle.y })
				expect(next.left >= last.left).toBe(true)
				expect(next.top).toBe(last.top)
				last = next
			end
		end
	end)

	it("lifts a pointed-at card clear of the build bar, the tools and the notices while building", function()
		for _, screen in SCREENS do
			local hud = hudFor(screen, true)
			local placed = hud.placed
			local bar = placed.bar :: HudLayout.Rect
			-- The find card and the tip over the bar, in the middle, as hud/Lane stacks them.
			local notices = { left = bar.left + 40, top = bar.top - 160, right = bar.right - 40, bottom = bar.top - 8 }
			hud.extra = { notices }
			local size = sizeOf(hud, CRAFTER)
			for x = 0, hud.screen.x, 40 do
				for _, y in { bar.top - 60, bar.top - 20, (bar.top + bar.bottom) / 2 } do
					local spot = CardSpot.pointer(hud, size, { x = x, y = y })
					local card =
						{ left = spot.left, top = spot.top, right = spot.left + size.x, bottom = spot.top + size.y }
					for _, one in { bar, placed.tools, notices } :: { HudLayout.Rect? } do
						if one and HudLayout.overlaps(card, one) then
							error(`{screen.name}: the card at {x},{y} covers {one.left},{one.top}`)
						end
					end
				end
			end
		end
	end)

	it("slides a pointed-at card right, clear of the cash, the bag and the menu", function()
		for _, screen in SCREENS do
			local hud = hudFor(screen, false)
			local placed = hud.placed
			local size = sizeOf(hud, CRAFTER)
			for x = 0, 200, 20 do
				for y = 0, hud.screen.y / 2, 20 do
					local spot = CardSpot.pointer(hud, size, { x = x, y = y })
					local card =
						{ left = spot.left, top = spot.top, right = spot.left + size.x, bottom = spot.top + size.y }
					for _, one in { placed.cash, placed.bag, placed.rail } do
						if HudLayout.overlaps(card, one) then
							error(`{screen.name}: the card at {x},{y} covers {one.left},{one.top}`)
						end
					end
				end
			end
		end
	end)

	it("keeps a pointed-at card off the Core Quest card, the guide's line and the layer buttons", function()
		for _, screen in SCREENS do
			local hud = hudFor(screen, false)
			local placed = hud.placed
			local size = sizeOf(hud, CRAFTER)
			for x = 0, hud.screen.x, 40 do
				for y = 0, hud.screen.y / 2, 20 do
					local spot = CardSpot.pointer(hud, size, { x = x, y = y })
					local card =
						{ left = spot.left, top = spot.top, right = spot.left + size.x, bottom = spot.top + size.y }
					for _, one in { placed.order, placed.guide, placed.rush, placed.gauge } :: { HudLayout.Rect? } do
						if one and HudLayout.overlaps(card, one) then
							error(`{screen.name}: the card at {x},{y} covers {one.left},{one.top}`)
						end
					end
				end
			end
		end
	end)

	it("keeps a pointed-at card off the hammer that starts build mode", function()
		for _, screen in SCREENS do
			local hud = hudFor(screen, false)
			local hammer = HudLayout.hammer(hud.compact, hud.screen.x, hud.screen.y, hud.jump)
			hud.extra = { hammer }
			local size = sizeOf(hud, CRAFTER)
			for x = 0, hud.screen.x, 40 do
				for y = hud.screen.y / 2, hud.screen.y, 20 do
					local spot = CardSpot.pointer(hud, size, { x = x, y = y })
					local card =
						{ left = spot.left, top = spot.top, right = spot.left + size.x, bottom = spot.top + size.y }
					if HudLayout.overlaps(card, hammer) then
						error(`{screen.name}: the card at {x},{y} covers the hammer`)
					end
				end
			end
		end
	end)

	it(
		"keeps a building's card by touch off Done and the buttons round it, and off the building where there is room",
		function()
			for _, screen in SCREENS do
				if not screen.touch then
					continue
				end
				for _, building in { true, false } do
					local hands: { boolean } = if building then { false, true } else { false }
					for _, holding in hands do
						local hud = hudFor(screen, building)
						local corner = HudLayout.cornerButtons({
							compact = hud.compact,
							width = hud.screen.x,
							height = hud.screen.y,
							building = building,
							touch = true,
							jump = hud.jump,
							holding = holding,
						})
						expect(corner.hammer ~= nil).toBe(true)
						expect(corner.Place ~= nil and corner.Cancel ~= nil and corner.Rotate ~= nil).toBe(holding)
						hud.extra = {}
						for _, button in corner do
							table.insert(hud.extra :: { HudLayout.Rect }, button)
						end
						local placed = hud.placed
						local clearOf: { HudLayout.Rect } = table.clone(hud.extra :: { HudLayout.Rect })
						for _, one in
							{
								placed.cash,
								placed.bag,
								placed.gauge,
								placed.order,
								placed.guide,
								placed.rush,
								placed.bar,
								placed.tools,
								if building then nil else placed.rail,
							} :: { HudLayout.Rect? }
						do
							if one then
								table.insert(clearOf, one)
							end
						end
						local edge = CardSpot.EDGE
						local topmost = placed.chips.top + placed.chips.height + edge
						-- Whether there is a place on the screen clear of the HUD and of the point.
						local function hasRoom(size: Point, x: number, y: number): boolean
							for left = edge, hud.screen.x - edge - size.x, 6 do
								for top = topmost, hud.screen.y - edge - size.y, 6 do
									local isClear = not (
										x > left - edge
										and x < left + size.x + edge
										and y > top - edge
										and y < top + size.y + edge
									)
									if isClear then
										local card = {
											left = left - edge,
											top = top - edge,
											right = left + size.x + edge,
											bottom = top + size.y + edge,
										}
										for _, one in clearOf do
											if HudLayout.overlaps(card, one) then
												isClear = false
												break
											end
										end
									end
									if isClear then
										return true
									end
								end
							end
							return false
						end
						local done = corner.hammer
						-- With the Upgrade button, which is taller, too.
						for _, card in { CRAFTER, POINTED, SHORT } do
							local size = sizeOf(hud, card)
							for x = done.left - 160, math.min(hud.screen.x, done.right + 90), 14 do
								for y = done.top - 170, hud.screen.y, 14 do
									local spot = CardSpot.pointer(hud, size, { x = x, y = y })
									local at = {
										left = spot.left,
										top = spot.top,
										right = spot.left + size.x,
										bottom = spot.top + size.y,
									}
									local where =
										`{screen.name}, building {building}, holding {holding}, {size.y} tall, at {x},{y}`
									for name, button in corner do
										if HudLayout.overlaps(at, button) then
											error(`{where}: the card is over {name}`)
										end
									end
									expect(onScreen(hud, spot, size)).toBe(true)
									if spot.over and hasRoom(size, x, y) then
										error(`{where}: the card is over what it is about, with room elsewhere`)
									end
								end
							end
						end
					end
				end
			end
		end
	)

	it("keeps a building's card off the button that builds a floor again, and the rest of the HUD", function()
		for _, screen in SCREENS do
			-- With short goals on the quest cards, and with the longest there can be.
			for _, cardWidth in { 0, 1000 } do
				local hud = hudFor(screen, true, cardWidth)
				local look = HudLayout.of(hud.compact).rebuild
				local at = { width = hud.screen.x, height = hud.screen.y }
				local rebuild = HudLayout.overBar(hud.compact, at, look.width, look.height)
				local extra = cornerOf(hud, true, screen.touch, false)
				table.insert(extra, rebuild)
				hud.extra = extra
				local function check(where: string, spot: CardSpot.Spot, size: Point)
					local card =
						{ left = spot.left, top = spot.top, right = spot.left + size.x, bottom = spot.top + size.y }
					for _, one in extra do
						if HudLayout.overlaps(card, one) then
							error(`{screen.name}, {where}: the card covers {one.left},{one.top}`)
						end
					end
					expect(onScreen(hud, spot, size)).toBe(true)
				end
				-- Picked: low on the left.
				for _, card in { POINTED, SHORT } do
					local size = sizeOf(hud, card)
					local spot = CardSpot.building(hud, size)
					check(`picked, {size.y} tall`, spot, size)
					for _, name in coveredBy(hud, spot, size) do
						-- The banner's place is empty but for a few seconds, and the card steps aside for one then. With the
						-- longest goals a phone has no room for a tall card at all, and it steps aside for the build bar.
						local isAside = name == "banner" or (name == "bar" and hud.compact and cardWidth > 0)
						if not isAside then
							error(`{screen.name}, picked, {size.y} tall: the card covers {name}`)
						end
					end
				end
				for _, card in { CRAFTER, POINTED, SHORT } do
					local size = sizeOf(hud, card)
					for x = rebuild.left - size.x - 40, rebuild.right + 40, 20 do
						for y = rebuild.top - size.y - 40, hud.screen.y, 16 do
							check(`{size.y} tall, at {x},{y}`, CardSpot.pointer(hud, size, { x = x, y = y }), size)
						end
					end
				end
			end
		end
	end)

	it("keeps a pointed-at card off the pointer, or says that it can't", function()
		for _, screen in SCREENS do
			for _, building in { false, true } do
				local hud = hudFor(screen, building)
				local bar = hud.placed.bar
				-- The hammer, or a notice over the build bar.
				hud.extra = if bar
					then {
						{
							left = (hud.screen.x - hud.laneWidth) / 2,
							top = bar.top - (if hud.compact then 68 else 98),
							right = (hud.screen.x + hud.laneWidth) / 2,
							bottom = bar.top - 8,
						},
					}
					else { HudLayout.hammer(hud.compact, hud.screen.x, hud.screen.y, hud.jump) }
				-- While building it has no Upgrade button.
				local size = sizeOf(hud, if building then { x = CRAFTER.x, y = CRAFTER.y - 62 } else CRAFTER)
				for x = 0, hud.screen.x, 30 do
					for y = 0, hud.screen.y, 30 do
						local isOnHud = false
						for _, one in CardSpot.obstacles(hud) do
							local isBanner = one == hud.placed.banner
							if
								not isBanner
								and x >= one.left
								and x <= one.right
								and y >= one.top
								and y <= one.bottom
							then
								isOnHud = true
							end
						end
						local spot = CardSpot.pointer(hud, size, { x = x, y = y })
						local isOver = x > spot.left
							and x < spot.left + size.x
							and y > spot.top
							and y < spot.top + size.y
						expect(spot.over == true).toBe(isOver)
						expect(onScreen(hud, spot, size)).toBe(true)
						if isOver and not isOnHud and not hud.compact then
							error(`{screen.name}, building {building}: the card is over the pointer at {x},{y}`)
						end
					end
				end
			end
		end
	end)

	it("waits for the pointer on its way to the card, and only then", function()
		local size = { x = 300, y = 130 }
		local from = { x = 400, y = 300 }
		local spot = { left = from.x + CardSpot.POINTER.x, top = from.y + CardSpot.POINTER.y }
		expect(CardSpot.onTheWay({ x = 450, y = 340 }, from, spot, size)).toBe(true)
		expect(CardSpot.onTheWay({ x = 600, y = 400 }, from, spot, size)).toBe(true)
		expect(CardSpot.onTheWay({ x = 360, y = 300 }, from, spot, size)).toBe(false)
		expect(CardSpot.onTheWay({ x = 450, y = 260 }, from, spot, size)).toBe(false)
	end)

	it("measures how far the pointer is from the card's nearest edge", function()
		local size = { x = 300, y = 130 }
		local spot = { left = 400, top = 200 }
		expect(CardSpot.away({ x = 370, y = 250 }, spot, size)).toBe(30)
		expect(CardSpot.away({ x = 370, y = 160 }, spot, size)).toBe(50)
		expect(CardSpot.away({ x = 730, y = 370 }, spot, size)).toBe(50)
		expect(CardSpot.away({ x = 500, y = 250 }, spot, size)).toBe(0)
	end)
end)
