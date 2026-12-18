--!strict
-- When the floor's build grid shows: only in build mode, fading in and out quickly. Outside it the floor is plain, as the
-- art style wants it, and the grid doesn't compete with the factory. No Roblox APIs, so the tests run it under Lune.

local GridShow = {}

GridShow.FADE_SECONDS = 0.2

-- Whether the grid should be showing.
function GridShow.wanted(building: boolean, cinematic: boolean): boolean
	return building and not cinematic
end

-- How much of the grid shows, from 0 to 1, `dt` seconds on. `still` shows or hides it at once.
function GridShow.step(level: number, wanted: boolean, dt: number, still: boolean?): number
	local target = if wanted then 1 else 0
	if still then
		return target
	end
	local step = dt / GridShow.FADE_SECONDS
	return if level < target then math.min(level + step, target) else math.max(level - step, target)
end

return GridShow
