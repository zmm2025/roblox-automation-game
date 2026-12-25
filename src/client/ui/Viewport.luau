--!strict
-- What the UI knows about the screen. ScalingRoot and JumpButton keep it up to date.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Vide = require(ReplicatedStorage.Packages.Vide)

-- A rectangle in design pixels, relative to the HUD's top left.
export type Area = { left: number, top: number, width: number, height: number }

-- The free part of Roblox's top bar, in design pixels: from `left`, past Roblox's own buttons, to `right`, and `height`
-- tall. With no top bar its height is 0.
export type Strip = { left: number, right: number, height: number }

return {
	-- Pixels per design pixel.
	scale = Vide.source(1),
	-- Whether to use the phone layout.
	compact = Vide.source(false),
	-- The size of the HUD in design pixels: the whole screen inside any notch, Roblox's top bar included.
	size = Vide.source(Vector2.new(1280, 720)),
	-- The part of the top bar that the HUD may use.
	strip = Vide.source(table.freeze({ left = 164, right = 1280, height = 58 }) :: Strip),
	-- Where Roblox's jump button is, or nil when there isn't one.
	jumpButton = Vide.source(nil :: Area?),
	-- The window of the screen that's open, if it is one of Modal's: whose it is, where its top edge is, outline and all,
	-- and the top left corner of its close button, which stands a little over that edge.
	panel = Vide.source(nil :: { owner: any, top: number, close: { left: number, top: number } }?),
	-- Studio's Dev tab, while it shows in the top bar, in design pixels: see DevLayout.
	devTab = Vide.source(nil :: { left: number, top: number, right: number, bottom: number }?),
	-- The screen's size in pixels.
	screen = Vide.source(Vector2.zero),
	-- Where the HUD's top left is in the camera's view, in pixels: past the notch, on a phone that has one.
	origin = Vide.source(Vector2.zero),
	-- For Studio captures: lays the UI out as if the screen were this many pixels, in its top left corner, and as if it
	-- were a touch screen or not.
	pretend = Vide.source(nil :: Vector2?),
	pretendTouch = Vide.source(false),
}
