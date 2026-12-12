--!strict
--# selene: allow(mixed_table)
-- Store.ticker, low in the middle of the screen: a line or two about what other players have found. Each goes by
-- itself. Out of the way while building.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Chip = require("../components/Chip")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Store = require("../../state/Store")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

local REGULAR = { height = 34, bottom = 120 }
local COMPACT = { height = 24, bottom = 80 }

local function Lines(layout: typeof(REGULAR)): any
	return New("Frame")({
		Name = "Ticker",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -layout.bottom),
		Size = UDim2.fromOffset(600, layout.height * 3 + 12),
		Visible = function()
			return not Store.buildActive() and Store.moment() == nil and Store.cinematic() == nil
		end,
		New("UIListLayout")({
			FillDirection = Enum.FillDirection.Vertical,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
		Vide.indexes(Store.ticker, function(line: () -> Store.TickerLine, index: number)
			return Chip({
				Name = "Line",
				height = layout.height,
				fill = Theme.fills.panelDeep,
				stroke = Theme.stroke.thin,
				LayoutOrder = index,
				New("UIScale")({
					Motion.popWhen(function()
						return line().id
					end, 1.15),
				}),
				Icon({
					name = function()
						return line().icon
					end,
					size = layout.height * 0.8,
					LayoutOrder = 1,
				}),
				Label({
					size = layout.height * 0.52,
					color = Theme.colors.gold,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromScale(0, 1),
					LayoutOrder = 2,
					Text = function()
						return line().text
					end,
				}),
			})
		end),
	})
end

return function(): any
	return Vide.switch(Viewport.compact)({
		[true] = function()
			return Lines(COMPACT)
		end,
		[false] = function()
			return Lines(REGULAR)
		end,
	})
end
