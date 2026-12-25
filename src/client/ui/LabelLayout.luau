--!strict
-- How big words floating in the world are drawn, how they keep off each other and off the HUD, and which of them get
-- their words. A label is sized in studs, so it shrinks with distance: never below a height that can be read, and never
-- above a height that would crowd the view when the camera is close. Where two would overlap on the screen, the less
-- important one moves up out of the way. One that would sit under the HUD is not drawn, save a button that the player
-- needs, which slides clear of it. And
-- only the few status badges nearest the camera, and the one under the pointer, are drawn with their words: the rest
-- are an icon. Pure, so the tests run it under Lune.

export type Rect = {
	-- Its middle and size on the screen, in pixels.
	x: number,
	y: number,
	width: number,
	height: number,
	-- The higher, the more it matters: it keeps its place, and the others move.
	priority: number,
}

local LabelLayout = {}

-- How much each kind of label matters, when two would overlap: the higher keeps its place. A machine's badge or icon
-- comes before a lift or pad sign, so a sign moves out of the way rather than sitting across a machine's status.
LabelLayout.BREAK = 4
LabelLayout.BADGE = 3
LabelLayout.ICON = 2
LabelLayout.SIGN = 1

-- The least height of a label on the screen, in pixels, where it can still be read.
LabelLayout.MIN_HEIGHT = 26
-- The most, in design pixels: the caller makes it pixels with the UI's scale. Close up, a label is no bigger than the
-- HUD's own chips.
LabelLayout.MAX_HEIGHT = 30
-- How many status badges are drawn with their words: the nearest ones. The one under the pointer is too.
LabelLayout.MOST_WORDY = 3
-- How near the pointer a badge's middle must be to count as under it, in its own heights.
LabelLayout.POINTER_REACH = 1.6
-- The most a label moves up out of the way, in its own heights.
LabelLayout.MOST_LIFT = 4
-- Room left between two labels, in pixels.
LabelLayout.GAP = 3
-- The furthest a button slides to be clear of the HUD, in its own widths, and how much further than that it may be once
-- it has slid, so that it doesn't blink at the very edge.
LabelLayout.MOST_SLIDE = 1.5
LabelLayout.SLIDE_SLACK = 0.1
-- Room left between it and the HUD, in pixels: both have an outline.
LabelLayout.SLIDE_GAP = 6
-- How much nearer another way out has to be, in its own widths, before it changes over to it.
LabelLayout.KEEP_WAY = 0.35

-- How big a label `wide` by `high` studs is on the screen, in pixels, `depth` studs in front of a camera with a
-- vertical field of view in degrees and a viewport `screenHeight` pixels high. It grows as it goes, if it must, to be
-- at least `minHeight` high, and close up it is at most `maxHeight` high, in pixels. With no `maxHeight` it has no
-- most. A most below the least counts as the least.
function LabelLayout.pixels(
	wide: number,
	high: number,
	depth: number,
	fieldOfView: number,
	screenHeight: number,
	minHeight: number?,
	maxHeight: number?
): (number, number)
	local perStud = screenHeight / (2 * math.max(depth, 0.1) * math.tan(math.rad(fieldOfView) / 2))
	local width, height = wide * perStud, high * perStud
	local least = minHeight or LabelLayout.MIN_HEIGHT
	if height <= 0 then
		return width, height
	end
	if height < least then
		width, height = width * least / height, least
	elseif maxHeight and height > math.max(maxHeight, least) then
		local most = math.max(maxHeight, least)
		width, height = width * most / height, most
	end
	return width, height
end

-- A rectangle on the screen that labels keep out of, in pixels.
export type Area = { left: number, top: number, right: number, bottom: number }

-- Whether a label is under any of the HUD's areas.
function LabelLayout.covered(rect: Rect, areas: { Area }): boolean
	local left, right = rect.x - rect.width / 2, rect.x + rect.width / 2
	local top, bottom = rect.y - rect.height / 2, rect.y + rect.height / 2
	for _, area in areas do
		if left < area.right and area.left < right and top < area.bottom and area.top < bottom then
			return true
		end
	end
	return false
end

-- Whether a label moved up out of another's way by `lift` of its heights (as LabelLayout.stack gives) is then under the
-- HUD, and so waits instead of being cut in half by a card.
function LabelLayout.liftedCovered(rect: Rect, lift: number, areas: { Area }): boolean
	if lift == 0 then
		return false
	end
	local lifted = table.clone(rect)
	lifted.y -= lift * rect.height
	return LabelLayout.covered(lifted, areas)
end

-- Whether a label is cut by the bottom edge of a screen this many pixels high. Half off the bottom, a label reads as a
-- stray HUD pill, so it waits until it is wholly on screen.
function LabelLayout.cutAtBottom(rect: Rect, screenHeight: number): boolean
	return rect.y + rect.height / 2 > screenHeight and rect.y - rect.height / 2 < screenHeight
end

-- How far something is moved on the screen, in pixels: right and down.
export type Slide = { x: number, y: number }

-- How far a button in the world slides to be clear of the HUD's areas: sideways or up, or both, by the least it can,
-- wholly on the `screen`, and down only where there is no other way, as under the cards at the top. Zero where it is clear already, and nil where it would have to go too far. `before` is what
-- this gave a moment ago. It stays on the side it went to until the other is clearly nearer, so that it doesn't hop from
-- one side of a HUD button to the other as the camera moves a little.
function LabelLayout.slide(rect: Rect, areas: { Area }, screen: Area, before: Slide?): Slide?
	local gap = LabelLayout.SLIDE_GAP
	local halfWide, halfHigh = rect.width / 2, rect.height / 2
	-- Where its middle can't be.
	local blocks: { Area } = {}
	for _, area in areas do
		table.insert(blocks, {
			left = area.left - halfWide - gap,
			top = area.top - halfHigh - gap,
			right = area.right + halfWide + gap,
			bottom = area.bottom + halfHigh + gap,
		})
	end
	local function blocked(x: number, y: number): boolean
		for _, block in blocks do
			if x > block.left and x < block.right and y > block.top and y < block.bottom then
				return true
			end
		end
		return false
	end
	if not blocked(rect.x, rect.y) and not LabelLayout.cutAtBottom(rect, screen.bottom) then
		return { x = 0, y = 0 }
	end

	-- The nearest place is straight across or up from where it is, or at a corner between two edges.
	local left, right = screen.left + halfWide + gap, screen.right - halfWide - gap
	local top, bottom = screen.top + halfHigh + gap, screen.bottom - halfHigh - gap
	local across, upright = { rect.x, left, right }, { rect.y, top, bottom }
	for _, block in blocks do
		table.insert(across, block.left)
		table.insert(across, block.right)
		table.insert(upright, block.top)
		table.insert(upright, block.bottom)
	end
	local most = (LabelLayout.MOST_SLIDE + (if before then LabelLayout.SLIDE_SLACK else 0)) * rect.width
	local best: Slide?, bestFar = nil, math.huge
	local down: Slide?, downFar = nil, math.huge
	local kept: Slide?, keptFar, keptApart = nil, math.huge, math.huge
	for _, x in across do
		if x < left or x > right then
			continue
		end
		for _, y in upright do
			local slide = { x = x - rect.x, y = y - rect.y }
			local far = math.sqrt(slide.x ^ 2 + slide.y ^ 2)
			if y < top or y > bottom or far > most or blocked(x, y) then
				continue
			end
			if y > rect.y and far < downFar then
				down, downFar = slide, far
			elseif y <= rect.y and far < bestFar then
				best, bestFar = slide, far
			end
			if before then
				local apart = math.sqrt((slide.x - before.x) ^ 2 + (slide.y - before.y) ^ 2)
				if apart < keptApart then
					kept, keptFar, keptApart = slide, far, apart
				end
			end
		end
	end
	if best == nil then
		best, bestFar = down, downFar
	end
	return if kept and keptFar <= bestFar + LabelLayout.KEEP_WAY * rect.width then kept else best
end

-- The least height, in pixels, of a button that a thumb has to hit: `thumb` while the player is within `near` studs of
-- it, then less and less to `least` at `far` studs, so that it doesn't jump in size as they walk.
function LabelLayout.leastFor(away: number, thumb: number, least: number, near: number, far: number): number
	return thumb + (least - thumb) * math.clamp((away - near) / (far - near), 0, 1)
end

export type Badge = {
	-- Its middle on the screen and its height, in pixels, and how far it is from the camera.
	x: number,
	y: number,
	height: number,
	depth: number,
}

-- Which badges are drawn with their words: the nearest few, and the one nearest the pointer if it is under it. The rest
-- are drawn as an icon. `pointer` is nil where there isn't one, such as on a touch screen.
function LabelLayout.wordy(badges: { Badge }, pointer: { x: number, y: number }?): { boolean }
	local order = {}
	for index in badges do
		table.insert(order, index)
	end
	table.sort(order, function(a, b)
		if badges[a].depth ~= badges[b].depth then
			return badges[a].depth < badges[b].depth
		end
		return a < b
	end)
	local wordy: { boolean } = table.create(#badges, false)
	for place, index in order do
		wordy[index] = place <= LabelLayout.MOST_WORDY
	end
	if pointer then
		local best: number? = nil
		local bestGap = math.huge
		for index, badge in badges do
			local gap = math.sqrt((badge.x - pointer.x) ^ 2 + (badge.y - pointer.y) ^ 2)
			if gap <= badge.height * LabelLayout.POINTER_REACH and gap < bestGap then
				best, bestGap = index, gap
			end
		end
		if best then
			wordy[best] = true
		end
	end
	return wordy
end

local function overlaps(a: Rect, ay: number, b: Rect, by: number): boolean
	return math.abs(a.x - b.x) < (a.width + b.width) / 2 + LabelLayout.GAP
		and math.abs(ay - by) < (a.height + b.height) / 2 + LabelLayout.GAP
end

-- How far each label moves up, in its own heights, so that none overlap: the most important keep their places.
function LabelLayout.stack(rects: { Rect }): { number }
	local order = {}
	for index in rects do
		table.insert(order, index)
	end
	table.sort(order, function(a, b)
		local first, second = rects[a], rects[b]
		if first.priority ~= second.priority then
			return first.priority > second.priority
		end
		-- The lower on the screen first, so that the ones above it move further up.
		if first.y ~= second.y then
			return first.y > second.y
		end
		return a < b
	end)
	local lifts: { number } = table.create(#rects, 0)
	local placed: { { rect: Rect, y: number } } = {}
	for _, index in order do
		local rect = rects[index]
		local lift = 0
		local y = rect.y
		while lift < LabelLayout.MOST_LIFT do
			local clear = true
			for _, other in placed do
				if overlaps(rect, y, other.rect, other.y) then
					clear = false
					break
				end
			end
			if clear then
				break
			end
			lift += 1
			y = rect.y - lift * (rect.height + LabelLayout.GAP)
		end
		lifts[index] = lift
		table.insert(placed, { rect = rect, y = y })
	end
	return lifts
end

return LabelLayout
