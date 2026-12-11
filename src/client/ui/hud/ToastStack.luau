--!strict
--# selene: allow(mixed_table)
-- The toasts, top centre. Separate from the rest of the HUD so that they show over an open screen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Toasts = require("../components/Toasts")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

-- `centreShift` is the HUD's.
local REGULAR = { height = 50, top = 148, centreShift = 0 }
local COMPACT = { height = 32, top = 122, centreShift = -34 }

local function Stack(layout: typeof(REGULAR)): any
	return Toasts({
		height = layout.height,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, layout.centreShift, 0, layout.top),
		ZIndex = 5,
	})
end

return function(): any
	return Vide.switch(Viewport.compact)({
		[true] = function()
			return Stack(COMPACT)
		end,
		[false] = function()
			return Stack(REGULAR)
		end,
	})
end
