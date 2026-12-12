--!strict
-- What the UI knows about the screen. ScalingRoot and JumpButton keep it up to date.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Vide = require(ReplicatedStorage.Packages.Vide)

-- A rectangle in design pixels, relative to the HUD's top left.
export type Area = { left: number, top: number, width: number, height: number }

return {
	-- Pixels per design pixel.
	scale = Vide.source(1),
	-- Whether to use the phone layout.
	compact = Vide.source(false),
	-- The size of the HUD in design pixels.
	size = Vide.source(Vector2.new(1280, 664)),
	-- Where Roblox's jump button is, or nil when there isn't one.
	jumpButton = Vide.source(nil :: Area?),
	-- How far down the chips across the top middle of the HUD reach, in design pixels (see TopRow), so the guide's
	-- banner goes below them.
	topRowBottom = Vide.source(0),
	-- How far down the guide's banner reaches while it shows, in design pixels, or 0, so the notices go below it.
	guideBottom = Vide.source(0),
	-- The screen's size in pixels.
	screen = Vide.source(Vector2.zero),
	-- For Studio captures: lays the UI out as if the screen were this many pixels, in its top left corner.
	pretend = Vide.source(nil :: Vector2?),
}
