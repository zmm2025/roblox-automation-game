--!strict
-- Which items get drawn when there are too many: the nearest first, and everything on the camera's floor before any on
-- the floors next to it. Items are counted in bands by distance. No Roblox APIs, so the tests run it under Lune.

local Budget = {}

-- Bands on each of the camera's floor and the floors next to it.
Budget.BANDS_PER_FLOOR = 64
local BAND_STUDS = 4

Budget.BANDS = Budget.BANDS_PER_FLOOR * 2

-- The band of something so many studs and floors away from the camera, from 1, or nil when it's too far down or up to
-- draw at all.
function Budget.band(studs: number, floorsAway: number): number?
	if floorsAway > 1 then
		return nil
	end
	return floorsAway * Budget.BANDS_PER_FLOOR + math.min(studs // BAND_STUDS, Budget.BANDS_PER_FLOOR - 1) + 1
end

-- How far over the most a band already drawn may go before it's dropped. Without it, the furthest band came and went
-- from one tick to the next as items crossed a band's edge, and the items at the edge blinked.
Budget.SLACK = 0.15

-- The furthest band to draw, given how many items there are in each and the most to draw. The last band may be drawn in
-- part. `current`, the band drawn to now, is kept while it holds no more than a little over the most.
function Budget.furthest(counts: { number }, most: number, current: number?): number
	local total = 0
	local fresh = Budget.BANDS
	for band = 1, Budget.BANDS do
		total += counts[band]
		if total >= most then
			fresh = band
			break
		end
	end
	if current == nil or current <= fresh then
		return fresh
	end
	local held = 0
	for band = 1, current do
		held += counts[band]
	end
	return if held <= most * (1 + Budget.SLACK) then current else fresh
end

return Budget
