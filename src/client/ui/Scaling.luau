--!strict
-- Works out how big the UI should be for a screen, and which layout it gets. Pure, so it can be tested.
--
-- Sizes in the UI are design pixels. There are two layouts, each drawn for one size of screen and scaled to fit others.
-- A screen here is all of it inside any notch, Roblox's top bar included: the HUD uses the free part of that bar.
--
-- The regular layout is for a mouse or a gamepad at any window height, and for tablets. The compact one is for phones:
-- touch on a short screen, or a screen too narrow for the regular layout at a size that can still be read.

export type Scaling = { scale: number, compact: boolean }

-- A touch screen shorter than this is a phone in landscape; every tablet is taller.
local PHONE_BELOW = 600
-- Narrower than this, the regular layout would be drawn below its smallest size.
local NARROW_BELOW = 768

local Scaling = {}

Scaling.REGULAR = { width = 1280, height = 600, min = 0.6, max = 2.4 }
Scaling.COMPACT = { width = 752, height = 360, min = 0.9, max = 1.4 }

function Scaling.compute(width: number, height: number, touch: boolean?): Scaling
	local compact = width < NARROW_BELOW or (touch == true and height < PHONE_BELOW)
	local layout = if compact then Scaling.COMPACT else Scaling.REGULAR
	local fit = math.min(width / layout.width, height / layout.height)
	return { scale = math.clamp(fit, layout.min, layout.max), compact = compact }
end

return Scaling
