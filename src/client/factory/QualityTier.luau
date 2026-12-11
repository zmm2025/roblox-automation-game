--!strict
-- Picks how much to draw from how long frames take. No Roblox APIs, so the tests run it under Lune.

export type QualityTier = {
	tier: number,
	highest: number,
	-- Recent frame time, smoothed.
	frame: number,
	slowFor: number,
	fastFor: number,
}

local SLOW_FRAME = 1 / 40
local FAST_FRAME = 1 / 55
local SECONDS_TO_DROP = 3
local SECONDS_TO_RISE = 20
-- A frame longer than this is something loading, or the window being in the background.
local HITCH = 0.25

local QualityTier = {}

function QualityTier.new(tier: number, highest: number): QualityTier
	return { tier = tier, highest = highest, frame = 1 / 60, slowFor = 0, fastFor = 0 }
end

-- Counts a frame that took `dt` seconds. Returns whether the tier changed.
function QualityTier.update(self: QualityTier, dt: number): boolean
	if dt > HITCH then
		return false
	end
	self.frame += (dt - self.frame) * math.min(dt * 2, 1)
	self.slowFor = if self.frame > SLOW_FRAME then self.slowFor + dt else 0
	self.fastFor = if self.frame < FAST_FRAME then self.fastFor + dt else 0

	local change = 0
	if self.slowFor >= SECONDS_TO_DROP and self.tier > 1 then
		change = -1
	elseif self.fastFor >= SECONDS_TO_RISE and self.tier < self.highest then
		change = 1
	end
	if change == 0 then
		return false
	end
	self.tier += change
	self.slowFor = 0
	self.fastFor = 0
	return true
end

return QualityTier
