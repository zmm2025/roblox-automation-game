--!strict
-- Works out how big the UI should be for a screen. Pure, so it can be tested.
--
-- Sizes in the UI are design pixels. There are two layouts, each drawn for one size of screen (inside Roblox's safe
-- area) and scaled to fit others.

export type Scaling = { scale: number, compact: boolean }

local COMPACT_BELOW = 520 -- pixels tall; every phone in landscape, no tablet

local REGULAR = { width = 1280, height = 664, min = 0.78, max = 2.4 }
local COMPACT = { width = 752, height = 304, min = 0.9, max = 1.4 }

local Scaling = {}

function Scaling.compute(width: number, height: number): Scaling
	local compact = height < COMPACT_BELOW
	local layout = if compact then COMPACT else REGULAR
	local fit = math.min(width / layout.width, height / layout.height)
	return { scale = math.clamp(fit, layout.min, layout.max), compact = compact }
end

return Scaling
