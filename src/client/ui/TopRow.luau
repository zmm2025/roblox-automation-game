--!strict
-- Where the things across the top middle of the HUD go: the event chip, the power meter and the fuel hint under it, and
-- the Hyper Vein and overcharge chips. Each goes as near the middle as it can, below the one before, and never over the cash and bag chip
-- on the left, the order and Rush cards or the depth gauge on the right, or each other. When there isn't room, a chip
-- takes a smaller form, such as the event chip without its name and then without its time; and when even its smallest
-- doesn't fit, it moves down below whatever is in the way. Pure, so that it can be tested.
--   local placed = TopRow.place({ width = 752, centre = 342, top = 2, gap = 6, obstacles = { ... }, items = { ... } })
--   placed.event.x, placed.event.y, placed.event.form

local TopRow = {}

-- Something already on the screen, in design pixels.
export type Rect = { left: number, top: number, right: number, bottom: number }

-- One way to draw an item, as big as that.
export type Form = { width: number, height: number }

-- Something to place, in order from the top. Its forms go from the one it would rather be to the smallest.
export type Item = { id: string, forms: { Form } }

export type Input = {
	-- How wide the screen is, where the middle of the column is, and where the first item may go.
	width: number,
	centre: number,
	top: number,
	-- Kept clear around each item.
	gap: number,
	obstacles: { Rect },
	items: { Item },
}

export type Placed = { x: number, y: number, width: number, height: number, form: number }

-- How many times one item may be moved down looking for room before it's placed in its smallest form where it is.
local MOST_TRIES = 12

local function overlaps(a: Rect, b: Rect): boolean
	return a.left < b.right and b.left < a.right and a.top < b.bottom and b.top < a.bottom
end

-- The room across the screen at a height, from `top` to `bottom`: between what's in the way on the left of the middle
-- and what's in the way on the right of it.
local function room(input: Input, taken: { Rect }, top: number, bottom: number): (number, number, number?)
	local low, high = input.gap, input.width - input.gap
	-- The bottom of the nearest thing in the way, to move below when nothing fits.
	local below: number? = nil
	local function consider(rect: Rect)
		if rect.top < bottom + input.gap and top - input.gap < rect.bottom then
			if rect.right <= input.centre then
				low = math.max(low, rect.right + input.gap)
			elseif rect.left >= input.centre then
				high = math.min(high, rect.left - input.gap)
			else
				-- Across the middle: no room at all.
				low, high = input.width, 0
			end
			below = if below then math.min(below :: number, rect.bottom) else rect.bottom
		end
	end
	for _, rect in input.obstacles do
		consider(rect)
	end
	for _, rect in taken do
		consider(rect)
	end
	return low, high, below
end

function TopRow.place(input: Input): { [string]: Placed }
	local placed: { [string]: Placed } = {}
	local taken: { Rect } = {}
	local y = input.top
	for _, item in input.items do
		local tries = 0
		local chosen: Placed? = nil
		while chosen == nil do
			for index, form in item.forms do
				local low, high = room(input, taken, y, y + form.height)
				if high - low >= form.width then
					local x = math.clamp(input.centre - form.width / 2, low, high - form.width)
					chosen = { x = x, y = y, width = form.width, height = form.height, form = index }
					break
				end
			end
			if chosen == nil then
				tries += 1
				local smallest = item.forms[#item.forms]
				local _, _, below = room(input, taken, y, y + smallest.height)
				if below == nil or tries >= MOST_TRIES then
					-- Nothing more can be done: in the middle, as small as it gets.
					local x =
						math.clamp(input.centre - smallest.width / 2, 0, math.max(input.width - smallest.width, 0))
					chosen = { x = x, y = y, width = smallest.width, height = smallest.height, form = #item.forms }
				else
					y = math.max(y + 1, below :: number + input.gap)
				end
			end
		end
		local result = chosen :: Placed
		placed[item.id] = result
		table.insert(taken, {
			left = result.x,
			top = result.y,
			right = result.x + result.width,
			bottom = result.y + result.height,
		})
		y = result.y + result.height + input.gap
	end
	return placed
end

-- What is in the way across the top of the HUD, in design pixels: the cash and bag chip on the left, and on the right
-- the order card, the Rush card under it, and the settings button and depth gauge in the corner. These follow Hud,
-- CashDisplay, OrderCard and RushCard.
export type Shown = { order: boolean, rush: boolean, gauge: boolean }

TopRow.HUD = {
	compact = {
		margin = 8,
		top = 2,
		-- The cash display with the bag chip beside its rate.
		cash = { width = 240, height = 62 },
		order = { right = 96, width = 206, height = 74 },
		rush = { right = 96, width = 206, height = 62 },
		gauge = { right = 8, top = 4, width = 78 },
		gear = 0,
		-- The chips' heights.
		event = 28,
		power = 26,
		fuel = 22,
		boost = 24,
		centreShift = -34,
	},
	regular = {
		margin = 18,
		top = 8,
		cash = { width = 340, height = 140 },
		order = { right = 94, width = 316, height = 132 },
		rush = { right = 152, width = 258, height = 104 },
		gauge = { right = 18, top = 158, width = 124 },
		gear = 60,
		event = 42,
		power = 40,
		fuel = 30,
		boost = 34,
		centreShift = 0,
	},
}

function TopRow.obstacles(compact: boolean, width: number, height: number, shown: Shown): { Rect }
	local hud = if compact then TopRow.HUD.compact else TopRow.HUD.regular
	local top, margin = hud.top, hud.margin
	local rects: { Rect } = {
		{ left = margin, top = top, right = margin + hud.cash.width, bottom = top + hud.cash.height },
	}
	local below = top
	if shown.order then
		local order = hud.order
		table.insert(rects, {
			left = width - order.right - order.width,
			top = top,
			right = width - order.right,
			bottom = top + order.height,
		})
		below = top + order.height + 8
	end
	if shown.rush then
		local rush = hud.rush
		table.insert(rects, {
			left = width - rush.right - rush.width,
			top = below,
			right = width - rush.right,
			bottom = below + rush.height,
		})
	end
	if hud.gear > 0 then
		table.insert(
			rects,
			{ left = width - margin - hud.gear, top = top, right = width - margin, bottom = top + hud.gear }
		)
	end
	if shown.gauge then
		local gauge = hud.gauge
		table.insert(rects, {
			left = width - gauge.right - gauge.width,
			top = gauge.top,
			right = width - gauge.right,
			bottom = height,
		})
	end
	return rects
end

-- Whether any two of the placed items, or any of them and an obstacle, overlap. For tests.
function TopRow.overlapping(placed: { [string]: Placed }, obstacles: { Rect }): boolean
	local rects: { Rect } = {}
	for _, one in placed do
		table.insert(rects, { left = one.x, top = one.y, right = one.x + one.width, bottom = one.y + one.height })
	end
	for index, rect in rects do
		for other = index + 1, #rects do
			if overlaps(rect, rects[other]) then
				return true
			end
		end
		for _, obstacle in obstacles do
			if overlaps(rect, obstacle) then
				return true
			end
		end
	end
	return false
end

return TopRow
