--!strict
-- How big words floating in the world are drawn, and how they keep off each other. A label is sized in studs, so it
-- shrinks with distance: never below a height that can be read. Where two would overlap on the screen, the less
-- important one moves up out of the way. Pure, so the tests run it under Lune.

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

-- The least height of a label on the screen, in pixels, where it can still be read.
LabelLayout.MIN_HEIGHT = 26
-- The most a label moves up out of the way, in its own heights.
LabelLayout.MOST_LIFT = 4
-- Room left between two labels, in pixels.
LabelLayout.GAP = 3

-- How big a label `wide` by `high` studs is on the screen, in pixels, `depth` studs in front of a camera with a
-- vertical field of view in degrees and a viewport `screenHeight` pixels high. It grows as it goes, if it must, to be
-- at least `minHeight` high.
function LabelLayout.pixels(
	wide: number,
	high: number,
	depth: number,
	fieldOfView: number,
	screenHeight: number,
	minHeight: number?
): (number, number)
	local perStud = screenHeight / (2 * math.max(depth, 0.1) * math.tan(math.rad(fieldOfView) / 2))
	local width, height = wide * perStud, high * perStud
	local least = minHeight or LabelLayout.MIN_HEIGHT
	if height < least and height > 0 then
		width, height = width * least / height, least
	end
	return width, height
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
