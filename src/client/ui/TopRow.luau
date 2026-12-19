--!strict
-- Where the chips along the top of the HUD go: the event chip, the Hyper Vein and overcharge chips, the power meter and
-- the fuel hint. They sit side by side in one row, in the free part of Roblox's top bar, as near the middle of the
-- screen as there is room for, and never over the cash, the Core Quest card, the gear, or each other. Each chip has
-- forms from its fullest to its smallest, such as the event chip with its name, with only its time, and with only its
-- icon: when the row is too wide for the room, the chips take smaller forms, the last ones first. Only when even the
-- smallest forms don't fit do the last chips start a second row under the first. Pure, so that it can be tested.
--   local placed = TopRow.place({ width = 1280, centre = 640, top = 8, rowHeight = 40, gap = 6, obstacles = {...}, items = {...} })
--   placed.event.x, placed.event.y, placed.event.form, placed.event.row

local TopRow = {}

-- Something already on the screen, in design pixels.
export type Rect = { left: number, top: number, right: number, bottom: number }

-- One way to draw an item, as big as that.
export type Form = { width: number, height: number }

-- Something to place, in order from the left. Its forms go from the one it would rather be to the smallest.
export type Item = { id: string, forms: { Form } }

export type Input = {
	-- How wide the screen is, where the middle of the row would like to be, and where the first row starts.
	width: number,
	centre: number,
	top: number,
	-- How tall a row is. A chip shorter than that sits in the middle of it.
	rowHeight: number,
	-- Kept clear around each item.
	gap: number,
	obstacles: { Rect },
	items: { Item },
}

export type Placed = { x: number, y: number, width: number, height: number, form: number, row: number }

-- How many times a row may be moved down looking for room before its first chip is placed where it is.
local MOST_TRIES = 12

local function overlaps(a: Rect, b: Rect): boolean
	return a.left < b.right and b.left < a.right and a.top < b.bottom and b.top < a.bottom
end

-- The room across the screen at a height, from `top` to `bottom`: between what's in the way on the left of the middle
-- and what's in the way on the right of it. And the bottom of the nearest thing in the way, to move below.
local function room(input: Input, top: number, bottom: number): (number, number, number?)
	local low, high = input.gap, input.width - input.gap
	local below: number? = nil
	for _, rect in input.obstacles do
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
	return low, high, below
end

-- How wide the first `count` of some items are in a row, in the forms chosen for them.
local function total(items: { Item }, forms: { number }, count: number, gap: number): number
	local wide = 0
	for index = 1, count do
		wide += items[index].forms[forms[index]].width
	end
	return wide + math.max(count - 1, 0) * gap
end

-- The forms for the first `count` items that fit `span`, or nil when even their smallest don't. A chip only takes a
-- smaller form than the others once every chip after it has: the first chips keep their words longest.
local function fit(items: { Item }, count: number, span: number, gap: number): { number }?
	local forms: { number } = table.create(count, 1)
	while total(items, forms, count, gap) > span do
		-- The last of the chips that are in their fullest form of all and can still shrink.
		local pick: number? = nil
		for index = 1, count do
			if forms[index] < #items[index].forms and (pick == nil or forms[index] <= forms[pick :: number]) then
				pick = index
			end
		end
		if pick == nil then
			return nil
		end
		forms[pick] += 1
	end
	return forms
end

function TopRow.place(input: Input): { [string]: Placed }
	local placed: { [string]: Placed } = {}
	local waiting = table.clone(input.items)
	local y = input.top
	local row = 1
	local tries = 0
	while #waiting > 0 do
		local low, high, below = room(input, y, y + input.rowHeight)
		local span = high - low
		local count = #waiting
		local forms: { number }? = nil
		while count >= 1 do
			forms = fit(waiting, count, span, input.gap)
			if forms then
				break
			end
			count -= 1
		end
		if forms == nil then
			tries += 1
			if below ~= nil and tries < MOST_TRIES then
				-- Not even one fits here: below whatever is in the way.
				y = math.max(y + 1, below :: number + input.gap)
				continue
			end
			-- Nothing more can be done: the first of them in the middle, as small as it gets.
			count = 1
			forms = { #waiting[1].forms }
			low, high = 0, input.width
		end
		local chosen = forms :: { number }
		local wide = total(waiting, chosen, count, input.gap)
		local x = math.clamp(input.centre - wide / 2, low, math.max(high - wide, low))
		for index = 1, count do
			local item = waiting[index]
			local form = item.forms[chosen[index]]
			placed[item.id] = {
				x = x,
				y = y + (input.rowHeight - form.height) / 2,
				width = form.width,
				height = form.height,
				form = chosen[index],
				row = row,
			}
			x += form.width + input.gap
		end
		for _ = 1, count do
			table.remove(waiting, 1)
		end
		y += input.rowHeight + input.gap
		row += 1
		tries = 0
	end
	return placed
end

-- How far down the placed chips reach.
function TopRow.bottom(placed: { [string]: Placed }): number
	local bottom = 0
	for _, one in placed do
		bottom = math.max(bottom, one.y + one.height)
	end
	return bottom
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
