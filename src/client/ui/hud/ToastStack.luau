--!strict
--# selene: allow(mixed_table)
-- The toasts, top centre, in the lane they share with the chip under them (see Lane). Separate from the rest of the HUD
-- so that they show over an open screen, though never over its panel: when the panel leaves no room, they wait.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Lane = require("./Lane")
local New = require("../New")
local Store = require("../../state/Store")
local Toasts = require("../components/Toasts")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

local function Stack(layout: typeof(Lane.REGULAR)): any
	return Toasts({
		height = layout.rowHeight,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = function()
			return UDim2.new(0.5, layout.centreShift, 0, Lane.current().top)
		end,
		ZIndex = 5,
		Visible = function()
			return not Lane.current().hidden
		end,
		New("UIScale")({
			Scale = function()
				return Lane.current().scale
			end,
		}),
	})
end

return function(): any
	Vide.effect(function()
		Store.holdToasts(Lane.current().hidden)
	end)
	return Vide.switch(Viewport.compact)({
		[true] = function()
			return Stack(Lane.COMPACT)
		end,
		[false] = function()
			return Stack(Lane.REGULAR)
		end,
	})
end
