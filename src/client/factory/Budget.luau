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

-- The furthest band to draw, given how many items there are in each and the most to draw. The last band may be drawn in
-- part.
function Budget.furthest(counts: { number }, most: number): number
	local total = 0
	for band = 1, Budget.BANDS do
		total += counts[band]
		if total >= most then
			return band
		end
	end
	return Budget.BANDS
end

return Budget
