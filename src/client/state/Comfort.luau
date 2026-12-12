--!strict
-- The player's Visual FX level, for everything that shakes, flashes, freezes, bursts or moves the camera to ask. Roblox's
-- own reduced-motion setting counts as Minimal for the camera. Set from the player's saved settings (see juice/Mixer).

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VisualFx = require(ReplicatedStorage.Shared.rules.VisualFx)

local Comfort = {}

local level = VisualFx.FULL

function Comfort.set(chosen: number)
	level = math.clamp(chosen, VisualFx.FULL, VisualFx.MINIMAL)
end

function Comfort.level(): VisualFx.Level
	return VisualFx.of(level)
end

-- Whether the camera stays with the player, and moving things hold still.
function Comfort.still(): boolean
	return GuiService.ReducedMotionEnabled or VisualFx.of(level).still
end

-- How much of a screen shake to keep.
function Comfort.shake(): number
	return if GuiService.ReducedMotionEnabled then 0 else VisualFx.of(level).shake
end

function Comfort.flashes(): boolean
	return VisualFx.of(level).flashes and not GuiService.ReducedMotionEnabled
end

function Comfort.freezes(): boolean
	return VisualFx.of(level).freezes
end

-- How many of `count` particles to make.
function Comfort.particles(count: number): number
	return VisualFx.particles(level, count)
end

-- How much confetti to throw, as a share.
function Comfort.confetti(): number
	return VisualFx.of(level).confetti
end

return Comfort
