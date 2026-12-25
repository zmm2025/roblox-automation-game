--!strict
-- Where everything on the HUD goes, in design pixels, for a screen of any size. Persistent things keep to the edges and
-- to the free part of Roblox's top bar, so the middle of the screen stays clear:
--
--   [Roblox] [ event · Hyper Vein · overcharge · power · fuel ]   [Core Quest] (gear)
--   $ cash                                                        [next step ]   |
--   +rate                                                         [Rush Quest]  layer
--   [bag ▓▓░]                                                     [ notices  ]  buttons
--   [Shop]                                                                       |
--   [Collection]              (clear)                                         [charge]
--   [Recore]                                                                  [Build]
--                         [ build hotbar ]                    [tools]
--
-- On a phone the layer buttons are one, which opens a panel of them beside it, so that each is big enough for a thumb:
-- a button takes touches over at least 44 points (see TouchRule), and a phone's design pixel can be 0.9 of one.
--
-- Hud draws from this, TopRow and NoticeLane place the chips and notices in the room it leaves, and the tests check
-- that nothing overlaps at any screen size. Pure, so it runs under Lune.

local TopRow = require("./TopRow")

export type Rect = { left: number, top: number, right: number, bottom: number }

-- The free part of Roblox's top bar: see Viewport.
export type Strip = { left: number, right: number, height: number }

export type Input = {
	compact: boolean,
	-- The size of the screen.
	width: number,
	height: number,
	strip: Strip,
	-- What is showing.
	order: boolean,
	guide: boolean,
	-- The guide has a ring round the whole card: its line then sits clear of the ring instead of tucked under the card.
	ringed: boolean?,
	rush: boolean,
	building: boolean,
	-- Building by touch has its buttons round the jump button, and no Done on the bar.
	touch: boolean,
	-- Roblox's jump button, if there is one.
	jump: Rect?,
	-- How many buttons the menu has.
	railButtons: number?,
	-- How wide the quest cards have to be for what they say, on a phone, slim or full: see CardGoals.
	cardWidth: number?,
	-- Studio's Dev tab, in the top bar past Roblox's buttons: everything keeps clear of it as of them (see DevLayout).
	devTab: Rect?,
}

export type Placed = {
	-- Roblox's own buttons, and the part of its bar past the free part, if any.
	roblox: Rect?,
	beyond: Rect?,
	cash: Rect,
	bag: Rect,
	rail: Rect,
	gear: Rect,
	-- The Core Quest card: its full form, or its slim form while building.
	order: Rect?,
	-- The guide's line, under the card: as tall as this, and as wide as its words up to this.
	guide: Rect?,
	rush: Rect?,
	-- How big the Rush card is drawn: always 1, as it goes slim while building instead of smaller.
	rushScale: number,
	-- The layer buttons, with the meter under them. On a phone, the button that opens the panel of them, and the meter.
	gauge: Rect,
	-- Where that panel opens: beside the button, over whatever is there. Nil where the layer buttons are always out.
	layers: Rect?,
	-- The lane for notices: from `top` down to `bottom`, with its right edge at `right`.
	lane: { top: number, bottom: number, right: number },
	-- The row of chips along the top: where it starts, and how tall it is.
	chips: { top: number, height: number },
	-- Where the banner drops in under the top bar, between the cash on the left and the cards on the right.
	banner: Rect,
	-- The build bar, while building: the line that says what is selected, over the hotbar.
	bar: Rect?,
	-- The build tools, while building: in the bottom-right corner, or by touch or on a phone in the menu's place.
	tools: Rect?,
}

local HudLayout = {}

HudLayout.REGULAR = {
	margin = 14,
	-- From the right edge to the gear and the layer buttons.
	edge = 14,
	top = 6,
	gap = 8,
	gear = 48,
	-- The coin and the number, with the rate under them, and the bag under that.
	-- The Friend Boost chip is on the rate's row, after the rate: see HudLayout.boostLeft. `left` is as far as it goes, clear
	-- of the longest rate.
	cash = {
		width = 330,
		coin = 56,
		text = 48,
		rate = 24,
		rateHeight = 28,
		boost = { left = 204, middle = 68, height = 26 },
	},
	bag = { width = 214, height = 40, gap = 4, beside = false },
	-- The menu's buttons: `size` is how tall, `under` the room over them, and `dot` how far down
	-- the middle of a count is on one's right corner.
	rail = { width = 72, size = 72, gap = 10, columns = 1, under = 10, dot = 4 },
	-- `share`: the most of the screen's width it takes to say the whole goal. None keeps to `width`.
	order = { width = 316, height = 132, slim = 50, share = 0 },
	-- `pointer`: how far out from the card the guide's arrow reaches while the guide rings the card.
	guide = { height = 34, widest = 440, tuck = 4, clear = 10, pointer = 88 },
	rush = { width = 258, height = 104, building = 0.75 },
	-- `least`: with less room than this beside the cards while building on a phone, it goes under them.
	-- It is `low` tall there.
	banner = { width = 520, height = 64, gap = 8, least = 0, low = 64 },
	-- `button`, `gap` and `meter`: how tall the button that opens the layers' panel is, the gap under it, and how tall the
	-- meter is, where the layer buttons aren't always out.
	gauge = { width = 68, button = 0, gap = 0, meter = 0 },
	-- The panel of layers: how wide the Top Level's button is and each layer's, how tall a layer's is, how many are in a
	-- row, and the gaps between them and round them.
	layers = { rim = 0, width = 0, height = 0, columns = 3, gap = 0, pad = 0 },
	-- The Build button, the smaller ones round the jump button that place, cancel and rotate, and the gap between them.
	hammer = 88,
	hands = 82,
	corner = 16,
	-- The button that builds a floor again, over the build bar.
	rebuild = { width = 360, height = 66 },
	chip = 40,
	chipGap = 6,
	-- The build bar: its slots, the line over them that says what is selected, and the tools apart from them.
	bar = {
		slot = 72,
		slotHeight = 80,
		slotGap = 8,
		tool = 56,
		toolGap = 8,
		-- Over each row of tools, for the keycaps on their corners, so that a keycap never covers an icon.
		keyRoom = 15,
		tip = 28,
		tipGap = 6,
		bottom = 10,
	},
	centreShift = 0,
}

HudLayout.COMPACT = {
	margin = 8,
	-- Closer than the rest, so that buttons big enough for a thumb leave the quest cards their room.
	edge = 4,
	top = 2,
	gap = 6,
	gear = 50,
	-- The bag sits beside the rate.
	-- The Friend Boost chip is at the end of the cash's own row, over the bag.
	cash = {
		width = 240,
		coin = 34,
		text = 30,
		rate = 16,
		rateHeight = 24,
		boost = { left = 172, middle = 16, height = 20 },
	},
	bag = { width = 104, height = 24, gap = 0, beside = true },
	-- One row, so that the thumbstick has the room under it. Wide enough for the word "Collection", which puts the count
	-- on that button under the bag: it is low enough to be clear of it.
	rail = { width = 68, size = 50, gap = 6, columns = 3, under = 10, dot = 10 },
	order = { width = 206, height = 74, slim = 50, share = 0.46 },
	guide = { height = 24, widest = 300, tuck = 3, clear = 7, pointer = 88 },
	rush = { width = 206, height = 62, building = 0.75 },
	banner = { width = 360, height = 42, gap = 4, least = 200, low = 34 },
	gauge = { width = 50, button = 56, gap = 8, meter = 50 },
	layers = { rim = 52, width = 56, height = 50, columns = 3, gap = 6, pad = 9 },
	hammer = 62,
	hands = 58,
	corner = 10,
	rebuild = { width = 256, height = 46 },
	chip = 26,
	chipGap = 4,
	bar = {
		slot = 46,
		slotHeight = 50,
		slotGap = 4,
		tool = 44,
		toolGap = 6,
		keyRoom = 10,
		tip = 18,
		tipGap = 4,
		bottom = 4,
	},
	-- Keeps the hotbar clear of the buttons beside the jump button.
	centreShift = -34,
}

-- How many layers there are to put in the panel.
HudLayout.LAYERS = 6

-- How many buttons the menu has at the most: the Shop, the Collection and, once it is offered, Recore.
HudLayout.RAIL = 3

-- How many of the hotbar's slots there are, and how many tools there are with a mouse and by touch.
HudLayout.SLOTS = 8
HudLayout.TOOLS = { mouse = 7, touch = 6 }

local function rect(left: number, top: number, width: number, height: number): Rect
	return { left = left, top = top, right = left + width, bottom = top + height }
end

-- How much bigger the rate gets for a moment when it goes up.
HudLayout.RATE_POP = 1.25

-- Where the Friend Boost chip starts, beside a rate that wide: just clear of it, pop and all. On a phone it is on the
-- cash's row and stays where it is.
function HudLayout.boostLeft(compact: boolean, words: number, rate: number): number
	local left = HudLayout.of(compact).cash.boost.left
	return if compact then left else math.min(left, math.ceil(words + rate * HudLayout.RATE_POP) + 2)
end

function HudLayout.of(compact: boolean): typeof(HudLayout.REGULAR)
	return if compact then HudLayout.COMPACT else HudLayout.REGULAR
end

-- How wide the quest cards are on a screen that wide: as wide as the goals need, up to a share of the screen.
function HudLayout.cardWidth(compact: boolean, width: number, needed: number?): number
	local order = HudLayout.of(compact).order
	return math.clamp(needed or 0, order.width, math.max(order.width, math.floor(width * order.share)))
end

-- How big the panel of layers is.
function HudLayout.layersSize(compact: boolean): (number, number)
	local look = HudLayout.of(compact).layers
	local rows = math.ceil(HudLayout.LAYERS / look.columns)
	return look.rim + (look.width + look.gap) * look.columns + 2 * look.pad,
		look.height * rows + look.gap * (rows - 1) + 2 * look.pad
end

-- How wide the build bar is: its slots, and nothing else, so that they are in the middle of the screen.
function HudLayout.barWidth(compact: boolean): number
	local bar = HudLayout.of(compact).bar
	return bar.slot * HudLayout.SLOTS + bar.slotGap * (HudLayout.SLOTS - 1)
end

-- How many tools across the grid is: four in the bottom-right corner, in two rows, and three in the menu's place,
-- where the notices need the width.
function HudLayout.toolColumns(compact: boolean, touch: boolean): number
	return if HudLayout.toolsLeft(compact, touch) then 3 else 4
end

-- How big the tools' grid is.
function HudLayout.toolsSize(compact: boolean, touch: boolean): (number, number)
	local bar = HudLayout.of(compact).bar
	local count = if touch then HudLayout.TOOLS.touch else HudLayout.TOOLS.mouse
	local columns = HudLayout.toolColumns(compact, touch)
	local rows = math.ceil(count / columns)
	return bar.tool * columns + bar.toolGap * (columns - 1), (bar.tool + bar.keyRoom) * rows
end

-- The tools while they are in the menu's place, down the left of the screen; nil while they are in the corner.
function HudLayout.leftTools(placed: Placed): Rect?
	local tools = placed.tools
	return if tools and tools.left <= placed.cash.right then tools else nil
end

-- Between the build bar and what opens over it: a Sorter's or a Cargo Tube's choices.
HudLayout.OVER_BAR = 10
-- Between the boxes of those choices and of the tools beside them, on the smallest phone: an outline of 4 on each, and
-- 4 pixels that can be seen between the two.
HudLayout.PICKER_CLEAR = 12.5

-- How far right of the build bar's middle the choices over it go: not at all, unless that would put them against the
-- tools in the menu's place, as on a phone. `done` is where the drawn Done button starts: where there isn't room for the
-- whole gap at both ends, they get as much as each other.
function HudLayout.pickerShift(placed: Placed, done: number, wide: number, tall: number): number
	local bar, tools = placed.bar, HudLayout.leftTools(placed)
	if bar == nil or tools == nil then
		return 0
	end
	local clear = HudLayout.PICKER_CLEAR
	if bar.top - HudLayout.OVER_BAR - tall >= tools.bottom + clear then
		return 0
	end
	local middle = math.min(tools.right + clear + wide / 2, (tools.right + done) / 2)
	return math.max(middle - (bar.left + bar.right) / 2, 0)
end

-- Where those choices are, `wide` by `tall`: nil while there is no build bar for them to be over.
function HudLayout.picker(placed: Placed, done: number, wide: number, tall: number): Rect?
	local bar = placed.bar
	if bar == nil then
		return nil
	end
	local middle = (bar.left + bar.right) / 2 + HudLayout.pickerShift(placed, done, wide, tall)
	return rect(middle - wide / 2, bar.top - HudLayout.OVER_BAR - tall, wide, tall)
end

-- Whether the tools go in the menu's place, as by touch and on a phone, rather than in the bottom-right corner, where
-- the jump button and the buttons round it are by touch.
function HudLayout.toolsLeft(compact: boolean, touch: boolean): boolean
	return compact or touch
end

function HudLayout.place(input: Input): Placed
	local look = HudLayout.of(input.compact)
	local width, height, strip = input.width, input.height, input.strip
	local margin, top, gap = look.margin, look.top, look.gap

	local robloxRight = if input.devTab then math.max(strip.left, input.devTab.right) else strip.left
	local roblox = if strip.height > 0 and robloxRight > 0 then rect(0, 0, robloxRight, strip.height) else nil
	local beyond = if strip.height > 0 and strip.right < width - 1
		then rect(strip.right, 0, width - strip.right, strip.height)
		else nil

	-- The chips: in the middle of the top bar where it is tall enough for them, and at the top otherwise.
	local chipsTop = if strip.height >= look.chip + 2 * top then (strip.height - look.chip) / 2 else top

	-- Left: the cash under Roblox's buttons and the row of chips, the bag, then the menu.
	local cashTop = math.max(
		if strip.height > 0 then strip.height + (if input.compact then 2 else 4) else top,
		chipsTop + look.chip + look.chipGap
	)
	local cashHeight = look.cash.coin + look.cash.rateHeight
	local cash = rect(margin, cashTop, look.cash.width, cashHeight)
	local bag
	if look.bag.beside then
		bag = rect(
			margin + look.cash.width - look.bag.width,
			cash.bottom - look.bag.height,
			look.bag.width,
			look.bag.height
		)
	else
		bag = rect(margin, cash.bottom + look.bag.gap, look.bag.width, look.bag.height)
	end
	local buttons = input.railButtons or HudLayout.RAIL
	local columns = math.min(look.rail.columns, buttons)
	local rows = math.ceil(buttons / columns)
	local leftBottom = math.max(cash.bottom, bag.bottom)
	local rail = rect(
		margin,
		leftBottom + look.rail.under,
		look.rail.width * columns + look.rail.gap * (columns - 1),
		look.rail.size * rows + look.rail.gap * (rows - 1)
	)

	-- Right: the gear in the corner, the layer buttons under it, and the cards beside them.
	local gear = rect(width - look.edge - look.gear, top, look.gear, look.gear)
	local jump = input.jump
	local corner = if jump then jump.top else height - margin - look.hammer
	local gauge = {
		left = width - look.edge - look.gauge.width,
		top = gear.bottom + gap,
		right = width - look.edge,
		bottom = corner - gap,
	}
	local layers: Rect? = nil
	if look.gauge.button > 0 then
		-- Two buttons, as tall as they are, and the rest of the edge is the world's.
		gauge.bottom = math.min(gauge.bottom, gauge.top + look.gauge.button + look.gauge.gap + look.gauge.meter)
		local wide, tall = HudLayout.layersSize(input.compact)
		layers = rect(gauge.left - gap - wide, gauge.top, wide, tall)
	end
	local cardWidth = HudLayout.cardWidth(input.compact, width, input.cardWidth)
	local cardRight = gauge.left - gap - (if input.compact then 1 else 2)
	local below = top
	local order: Rect? = nil
	if input.order then
		local tall = if input.building then look.order.slim else look.order.height
		order = rect(cardRight - cardWidth, top, cardWidth, tall)
		below = top + tall
	end
	local guide: Rect? = nil
	if input.guide then
		-- Tucked under the card, but under the chips too, which reach lower than the slim card on a small tablet.
		local guideTop = if not input.order
			then top
			elseif input.ringed then below + look.guide.clear
			else math.max(below - look.guide.tuck, chipsTop + look.chip + look.chipGap)
		guide = rect(cardRight - look.guide.widest, guideTop, look.guide.widest, look.guide.height)
		below = guideTop + look.guide.height
	end
	-- While building, the Rush card goes slim along with the Core Quest card: one line each, the same width.
	local rush: Rect? = nil
	local rushScale = 1
	if input.rush then
		local rushTop = if below > top then below + gap else top
		-- On a phone it is always as wide as the Core Quest card.
		local wide = if input.building or input.compact then cardWidth else look.rush.width
		local tall = if input.building then look.order.slim else look.rush.height
		local placed = rect(cardRight - wide, rushTop, wide, tall)
		rush = placed
		below = placed.bottom
	end

	-- The banner: in the middle where it fits, and moved aside and narrowed where the cash or the cards would be in its
	-- way, so it never covers them. It keeps clear of the guide's line too, unless that would leave it too narrow to read,
	-- as on a phone: then the line steps aside for the few seconds it is up (see HudLayout.guideAside).
	-- Under the chips too, where they are not all in the top bar, as on a big monitor, whose bar is low for its scale.
	local bannerTop = math.max(strip.height, chipsTop + look.chip) + look.banner.gap
	local bannerTall = look.banner.height
	local bannerBottom = bannerTop + bannerTall
	-- It drops in from over the top of the screen, so on the right it keeps clear of anything on its way down too, such
	-- as the slim quest card while building, which sits higher than the banner ends up.
	local function across(withGuide: boolean): (number, number)
		local leftEdge, rightEdge = 0, width
		for _, one in { cash, bag, rail } do
			if one.top < bannerBottom and bannerTop < one.bottom then
				leftEdge = math.max(leftEdge, one.right + gap)
			end
		end
		local pointer = if input.ringed and order
			then rect(order.left - look.guide.pointer, order.top, look.guide.pointer, order.bottom - order.top)
			else nil
		local guides: { Rect? } = if withGuide then { guide, pointer } else {}
		for _, one in { gear, gauge, order, rush, guides[1], guides[2] } :: { Rect? } do
			if one and one.top < bannerBottom then
				rightEdge = math.min(rightEdge, one.left - gap)
			end
		end
		return leftEdge, rightEdge
	end
	local leftEdge, rightEdge = across(true)
	if rightEdge - leftEdge < look.banner.width * 0.6 then
		leftEdge, rightEdge = across(false)
	end
	if input.building and rightEdge - leftEdge < look.banner.least then
		-- A long goal on the slim cards leaves no room beside them, so it goes under them, passing over them on its way. It
		-- is as low as its words let it be, to end over a Sorter's choices.
		bannerTall = look.banner.low
		leftEdge, rightEdge = 0, cardRight
		for _, one in { order, rush } :: { Rect? } do
			if one then
				bannerTop = math.max(bannerTop, one.bottom + look.banner.gap)
			end
		end
		for _, one in { cash, bag, rail } do
			if one.top < bannerTop + bannerTall and bannerTop < one.bottom then
				leftEdge = math.max(leftEdge, one.right + gap)
			end
		end
	end
	local bannerWidth = math.max(0, math.min(look.banner.width, rightEdge - leftEdge))
	local bannerLeft = math.clamp(width / 2 - bannerWidth / 2, leftEdge, math.max(leftEdge, rightEdge - bannerWidth))
	local banner = rect(bannerLeft, bannerTop, bannerWidth, bannerTall)

	-- Bottom: the build bar, in one row in the middle, and its tools apart from it: in the bottom-right corner where the
	-- hammer was, or by touch and on a phone in the menu's place. They never push the slots aside.
	local bar: Rect? = nil
	local tools: Rect? = nil
	if input.building then
		local barWidth = HudLayout.barWidth(input.compact)
		local barHeight = look.bar.tip + look.bar.tipGap + look.bar.slotHeight
		local left = width / 2 + look.centreShift - barWidth / 2
		bar = rect(left, height - look.bar.bottom - barHeight, barWidth, barHeight)
		local toolsWidth, toolsHeight = HudLayout.toolsSize(input.compact, input.touch)
		if HudLayout.toolsLeft(input.compact, input.touch) then
			tools = rect(margin, leftBottom + (if input.compact then 2 else 10), toolsWidth, toolsHeight)
		else
			local inCorner =
				rect(width - margin - toolsWidth, height - look.bar.bottom - toolsHeight, toolsWidth, toolsHeight)
			tools = inCorner
			-- The layer buttons stop above them.
			gauge.bottom = math.min(gauge.bottom, inCorner.top - gap)
		end
	end

	-- The notices go under the cards, and stop above whatever is in the corner below them.
	local laneBottom = corner - gap
	if input.building then
		if input.touch and jump then
			-- The buttons that place, cancel and rotate, in two rows over the jump button.
			laneBottom = jump.top - 2 * (look.hammer + gap + 4) - gap
		elseif bar then
			laneBottom = math.min(bar.top, if tools and tools.left > bar.left then tools.top else bar.top) - gap
		end
	elseif not jump then
		laneBottom = height - margin - look.hammer - gap
	end
	local lane = { top = (if below > top then below + gap else top), bottom = laneBottom, right = cardRight }

	return {
		roblox = roblox,
		beyond = beyond,
		cash = cash,
		bag = bag,
		rail = rail,
		gear = gear,
		order = order,
		guide = guide,
		rush = rush,
		rushScale = rushScale,
		gauge = gauge,
		layers = layers,
		lane = lane,
		chips = { top = chipsTop, height = look.chip },
		banner = banner,
		bar = bar,
		tools = tools,
	}
end

-- The middle of a button in the bottom-right corner: the Build button (`column` 1, `row` 0) and, by touch, the ones that
-- place, cancel and rotate, round the jump button. `column` 1 is left of it, and `row` 1 is above it and 2 above that.
function HudLayout.beside(
	compact: boolean,
	width: number,
	height: number,
	jump: Rect?,
	column: number,
	row: number
): (number, number)
	local look = HudLayout.of(compact)
	if jump == nil then
		return width - look.margin - look.hammer / 2, height - look.margin - look.hammer / 2
	end
	local x = if column == 1 then jump.left - look.corner - look.hammer / 2 else (jump.left + jump.right) / 2
	local y = if row == 0
		then (jump.top + jump.bottom) / 2
		else jump.top - (look.corner + look.hands) * row + look.hands / 2
	return x, y
end

-- The buttons that place, cancel and rotate by touch: the column and the row of each, for HudLayout.beside.
HudLayout.HANDS = { Place = { 0, 1 }, Cancel = { 1, 1 }, Rotate = { 0, 2 } }

-- Where the hammer that starts build mode is, on a screen `width` by `height`: in the bottom-right corner, or by touch
-- just left of the jump button. Its key hint sits on its top-left corner, so that is kept clear too.
function HudLayout.hammer(compact: boolean, width: number, height: number, jump: Rect?): Rect
	local size = HudLayout.of(compact).hammer
	local x, y = HudLayout.beside(compact, width, height, jump, 1, 0)
	local hint = math.floor(size * 0.15)
	return { left = x - size / 2 - hint, top = y - size / 2 - hint, right = x + size / 2, bottom = y + size / 2 }
end

-- Kept between the guide's line and the banner: the outline of each, and a little of the world.
local LINE_CLEAR = 8

-- Whether the guide's line, with words that wide, steps aside while the banner is up: where the banner, or its way down
-- from the top of the screen, would touch it. `wide` is as wide as the line can be if not given.
function HudLayout.guideAside(placed: Placed, wide: number?): boolean
	local line, banner = placed.guide, placed.banner
	if line == nil then
		return false
	end
	local left = math.max(line.left, line.right - (wide or math.huge))
	return left < banner.right + LINE_CLEAR
		and banner.left < line.right + LINE_CLEAR
		and line.top < banner.bottom + LINE_CLEAR
end

-- The guide's arrow at a button: how long it is and how wide, outline and all, how far it bobs, and how far its point
-- keeps from the button at the near end of that.
HudLayout.ARROW = { long = 64, wide = 50, bob = 12, gap = 6 }

export type Arrow = {
	-- The place on the button's edge that it points at, and which way it points, in degrees: 0 is down.
	x: number,
	y: number,
	turn: number,
	-- All that it covers as it bobs.
	box: Rect,
}

-- Where the guide's arrow may go for a button, on a screen that size, the best first: over it in the lower part, from the
-- right at the left edge, from the left in the top right corner, which has the guide's line and the notices under it, and
-- from below in the rest of the top. In the bottom right corner it may go to the left of it too, as the layer buttons
-- are right over Build on a computer.
function HudLayout.arrowPlaces(button: Rect, width: number, height: number): { Arrow }
	local look = HudLayout.ARROW
	local x, y = (button.left + button.right) / 2, (button.top + button.bottom) / 2
	local near, far, half = look.gap, look.gap + look.bob + look.long, look.wide / 2
	if x < width * 0.2 then
		return {
			{ x = button.right, y = y, turn = 90, box = rect(button.right + near, y - half, far - near, look.wide) },
		}
	end
	local fromLeft =
		{ x = button.left, y = y, turn = -90, box = rect(button.left - far, y - half, far - near, look.wide) }
	if x > width * 0.6 and y < height * 0.4 then
		return { fromLeft }
	elseif y > height * 0.4 then
		local over = { x = x, y = button.top, turn = 0, box = rect(x - half, button.top - far, look.wide, far - near) }
		return if x > width * 0.8 then { over, fromLeft } else { over }
	end
	return {
		{ x = x, y = button.bottom, turn = 180, box = rect(x - half, button.bottom + near, look.wide, far - near) },
	}
end

-- Which of its places the arrow is drawn at: the first where it covers nothing in `others`, which is all that can be
-- pressed but the button it is for, and what else is up. Nil where there is none: the glow round the button is enough.
function HudLayout.arrowFor(places: { Arrow }, others: { Rect }): Arrow?
	for _, arrow in places do
		local isClear = true
		for _, one in others do
			isClear = isClear and not HudLayout.overlaps(arrow.box, one)
		end
		if isClear then
			return arrow
		end
	end
	return nil
end

-- The shaft of layer buttons down a computer's right edge (see DepthGauge): how tall the Top Level's button over it is,
-- the gap under that and between the layers, how far the layers are in from its edge, how tall the meter under it is and
-- the gap over that, and how big the mark of the layer the player is on is, a square on its corner.
HudLayout.SHAFT = { rim = 34, gap = 4, inset = 5, foot = 58, footGap = 8, here = 16 }

-- The part of the shaft that has the layers.
local function layersIn(gauge: Rect): Rect
	local shaft = HudLayout.SHAFT
	return {
		left = gauge.left + shaft.inset,
		top = gauge.top + HudLayout.shaftTop() + shaft.inset,
		right = gauge.right - shaft.inset,
		bottom = gauge.bottom - shaft.foot - shaft.footGap - shaft.inset,
	}
end

-- How far down the gauge the shaft starts.
function HudLayout.shaftTop(): number
	return HudLayout.SHAFT.rim + HudLayout.SHAFT.gap + 2
end

-- Where a layer's button is in the shaft.
function HudLayout.layerButton(gauge: Rect, number: number): Rect
	local inside, gap = layersIn(gauge), HudLayout.SHAFT.gap
	local tall = (inside.bottom - inside.top - gap * (HudLayout.LAYERS - 1)) / HudLayout.LAYERS
	return rect(inside.left, inside.top + (number - 1) * (tall + gap), inside.right - inside.left, tall)
end

-- Where the mark of the layer the player is on is, at the shaft's edge beside that layer's button.
function HudLayout.here(gauge: Rect, number: number): Rect
	local inside = layersIn(gauge)
	local share = (math.clamp(number, 1, HudLayout.LAYERS) - 0.5) / HudLayout.LAYERS
	local x, y = gauge.left - 1, inside.top + share * (inside.bottom - inside.top)
	-- From corner to corner, with its outline.
	local half = HudLayout.SHAFT.here * math.sqrt(2) / 2 + 2
	return rect(x - half, y - half, 2 * half, 2 * half)
end

-- What is up in the bottom-right corner, for HudLayout.cornerButtons.
export type Corner = {
	compact: boolean,
	width: number,
	height: number,
	building: boolean,
	touch: boolean,
	jump: Rect?,
	-- By touch, whether there is something in hand to place or cancel.
	holding: boolean?,
}

-- The game's own buttons in the bottom-right corner now, by name: the hammer, which is Done while building by touch and
-- has the tools in its place while building with a mouse, and by touch the ones round it for what is in hand. Whatever
-- keeps clear of the corner asks this, so that they all keep clear of the same buttons.
function HudLayout.cornerButtons(now: Corner): { [string]: Rect }
	local out: { [string]: Rect } = {}
	if now.touch or not now.building then
		out.hammer = HudLayout.hammer(now.compact, now.width, now.height, now.jump)
	end
	if now.building and now.touch and now.holding then
		local size = HudLayout.of(now.compact).hands
		for name, spot in HudLayout.HANDS :: { [string]: { number } } do
			local x, y = HudLayout.beside(now.compact, now.width, now.height, now.jump, spot[1], spot[2])
			out[name] = rect(x - size / 2, y - size / 2, size, size)
		end
	end
	return out
end

-- What the chips along the top have to keep clear of.
function HudLayout.obstacles(placed: Placed): { Rect }
	local rects: { Rect } = { placed.cash, placed.gear, placed.gauge }
	for _, one in { placed.roblox, placed.beyond, placed.order, placed.rush } :: { Rect? } do
		if one then
			table.insert(rects, one)
		end
	end
	return rects
end

-- Where the chips along the top go: in one row in the top bar. Where even their smallest forms don't fit in one row, as
-- with every chip at once on a phone, the rows start from the very top instead, so that two of them still end high up.
function HudLayout.placeChips(
	compact: boolean,
	width: number,
	placed: Placed,
	items: { TopRow.Item }
): { [string]: TopRow.Placed }
	local look = HudLayout.of(compact)
	local function from(top: number): { [string]: TopRow.Placed }
		return TopRow.place({
			width = width,
			centre = width / 2,
			top = top,
			rowHeight = placed.chips.height,
			gap = look.chipGap,
			obstacles = HudLayout.obstacles(placed),
			items = items,
		})
	end
	local chips = from(placed.chips.top)
	for _, chip in chips do
		if chip.row > 1 then
			return from(look.top)
		end
	end
	return chips
end

-- What is drawn in the top right of the screen: the area right of the middle and above the foot of the right edge. Only
-- the quest cards (and the Core Quest's step line under its card) may be there: see NoticeLane.TOP_RIGHT.
function HudLayout.topRight(placed: Placed, width: number): { [string]: Rect }
	local found: { [string]: Rect } = {}
	local maybe: { [string]: Rect? } = { order = placed.order, guide = placed.guide, rush = placed.rush }
	for name, one in maybe do
		if one and one.right > width / 2 and one.top < math.max(placed.gauge.bottom, placed.lane.bottom) * 0.6 then
			found[name] = one
		end
	end
	return found
end

-- Everything persistent that it places, by name, for the tests.
function HudLayout.rects(placed: Placed): { [string]: Rect }
	local rects: { [string]: Rect } = {
		cash = placed.cash,
		bag = placed.bag,
		rail = placed.rail,
		gear = placed.gear,
		gauge = placed.gauge,
	}
	local maybe: { [string]: Rect? } = {
		roblox = placed.roblox,
		order = placed.order,
		rush = placed.rush,
		bar = placed.bar,
		tools = placed.tools,
	}
	for name, one in maybe do
		rects[name] = one :: Rect
	end
	return rects
end

-- Something `width` by `height` just over the build bar, in its middle.
function HudLayout.overBar(
	compact: boolean,
	screen: { width: number, height: number },
	width: number,
	height: number
): Rect
	local look = HudLayout.of(compact)
	local bottom = screen.height
		- look.bar.bottom
		- look.bar.tip
		- look.bar.tipGap
		- look.bar.slotHeight
		- HudLayout.OVER_BAR
	return rect(screen.width / 2 + look.centreShift - width / 2, bottom - height, width, height)
end

-- What is on the HUD now, for HudLayout.keepOut.
export type Showing = Corner & {
	strip: Strip,
	-- The chips along the top, some of which are under the top strip on a phone.
	chips: { Rect }?,
	-- Whether a phone's panel of layers is open.
	layersOpen: boolean?,
	-- What is open over the build bar: a building's choices, or the button that builds a floor again.
	overBar: Rect?,
}

-- Where words floating in the world aren't drawn, so that none sits behind the HUD, by name: the top strip, the cash and
-- the bag, the quest cards with the guide's line, and every button there is. A new button of the HUD belongs here too:
-- HudButtons.spec fails until it is.
function HudLayout.keepOut(placed: Placed, now: Showing): { [string]: Rect }
	local out: { [string]: Rect } = {
		strip = rect(0, 0, now.width, now.strip.height),
		cash = placed.cash,
		bag = placed.bag,
		gauge = placed.gauge,
		gear = placed.gear,
	}
	local maybe: { [string]: Rect? } = {
		order = placed.order,
		guide = placed.guide,
		rush = placed.rush,
		rail = if now.building then nil else placed.rail,
		tools = if now.building then placed.tools else nil,
		bar = if now.building then placed.bar else nil,
		overBar = if now.building then now.overBar else nil,
		layers = if now.layersOpen then placed.layers else nil,
	}
	for name, one in maybe do
		out[name] = one :: Rect
	end
	if now.chips then
		for index, chip in now.chips do
			out[`chip{index}`] = chip
		end
	end
	for name, one in HudLayout.cornerButtons(now) do
		out[name] = one
	end
	return out
end

-- A chip along the top, as shares of its height: the padding at each end, the gap between the things in it, and, for a
-- button at its end such as the event chip's Home, the extra room before the button, which keeps the button's outline
-- off the words before it, and the room round the button's word.
HudLayout.CHIP = { padLeft = 0.22, padRight = 0.42, gap = 0.18, outline = 4, buttonGap = 0.34, buttonPad = 0.6 }

-- How wide a button at the end of a chip is, round a word that wide.
function HudLayout.chipButton(height: number, word: number): number
	return math.ceil(word + height * HudLayout.CHIP.buttonPad)
end

-- How wide a chip of some height is round things that wide, and a button round a word `button` wide at its end, if it
-- has one: its padding, the gaps between them, and its outline.
function HudLayout.chipWidth(height: number, widths: { number }, button: number?): number
	local look = HudLayout.CHIP
	local wide = height * (look.padLeft + look.padRight)
	local all = table.clone(widths)
	if button then
		table.insert(all, height * look.buttonGap + HudLayout.chipButton(height, button))
	end
	for index, width in all do
		wide += width + (if index > 1 then height * look.gap else 0)
	end
	return math.ceil(wide + look.outline)
end

function HudLayout.overlaps(a: Rect, b: Rect): boolean
	return a.left < b.right and b.left < a.right and a.top < b.bottom and b.top < a.bottom
end

return HudLayout
