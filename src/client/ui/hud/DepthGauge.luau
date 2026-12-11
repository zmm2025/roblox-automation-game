--!strict
--# selene: allow(mixed_table)
-- Right edge: the mine shaft, one cell per layer. A pin marks the player's floor, and the Core Drill bores down as it
-- charges towards the next breakthrough. Layers below it are dark.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Props = require("../Props")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Tooltip = require("../components/Tooltip")

export type Props = {
	compact: boolean,
	[any]: any,
}

local COUNT = #Theme.layers

local REGULAR = {
	width = 124,
	shaft = 64,
	beam = 14,
	drill = 38,
	number = 26,
	gap = 5,
	inset = 6,
	pinWidth = 52,
	pinHeight = 34,
	pinText = 21,
	foot = 62,
	footGap = 14,
	footText = 24,
	caption = 14,
	radius = 20,
}
local COMPACT = {
	width = 78,
	shaft = 38,
	beam = 9,
	drill = 22,
	number = 14,
	gap = 3,
	inset = 4,
	pinWidth = 34,
	pinHeight = 22,
	pinText = 14,
	foot = 26,
	footGap = 8,
	footText = 15,
	caption = 0,
	radius = 13,
}

local function unlocked(number: number): boolean
	return number <= Store.deepestFloor()
end

return function(props: Props): any
	local layout = if props.compact then COMPACT else REGULAR
	local cellRadius = layout.radius - layout.inset
	local beamSpace = layout.beam + 2
	local pinRadius = layout.pinHeight * 0.36

	-- How far down the shaft the drill is, 0 to 1.
	local function depth(): number
		return (Store.deepestFloor() - 1 + Store.coreCharge()) / COUNT
	end

	local function floorColor(): Color3
		return Theme.layers[math.clamp(Store.currentFloor(), 1, COUNT)].accent
	end

	local function cell(number: number): any
		local layer = Theme.layers[number]
		local open: Theme.Fill = { top = layer.glow, bottom = layer.wall, lip = layer.wall }
		local shut: Theme.Fill = {
			top = layer.wall:Lerp(Theme.colors.ink, 0.5),
			bottom = layer.wall:Lerp(Theme.colors.ink, 0.78),
			lip = layer.wall,
		}
		return New("Frame")({
			Name = `Layer{number}`,
			LayoutOrder = number,
			Size = UDim2.new(1, 0, 1 / COUNT, -layout.gap * (COUNT - 1) / COUNT),
			BackgroundColor3 = Theme.colors.white,
			Active = true,
			Tooltip.attach(Strings.layers[number].name),
			Shape.corner(cellRadius),
			Shape.fill(function()
				return if unlocked(number) then open else shut
			end),
			Shape.bevel(cellRadius, 0.5),
			Label({
				Text = tostring(number),
				size = layout.number,
				Position = UDim2.fromOffset(beamSpace, 0),
				Size = UDim2.new(1, -beamSpace, 1, 0),
				Visible = function()
					return unlocked(number)
				end,
			}),
			Icon({
				name = "lock",
				size = layout.number,
				color = Theme.colors.muted,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, beamSpace / 2, 0.5, 0),
				Visible = function()
					return not unlocked(number)
				end,
			}),
		})
	end

	local cells = {}
	for number = 1, COUNT do
		table.insert(cells, cell(number))
	end

	local drill = {
		New("Frame")({
			Name = "Beam",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromOffset(beamSpace / 2, 0),
			BackgroundColor3 = Theme.colors.white,
			ZIndex = 2,
			Motion.animate({
				Size = function()
					return UDim2.new(0, layout.beam, depth(), 0)
				end,
			}, Theme.motion.travel),
			Shape.corner(Theme.radius.round),
			Shape.fill(Theme.fills.white),
			Shape.outline(Theme.stroke.thin),
		}),
		New("Frame")({
			Name = "Drill",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(layout.drill, layout.drill),
			BackgroundTransparency = 1,
			ZIndex = 3,
			Motion.animate({
				Position = function()
					return UDim2.new(0, beamSpace / 2, depth(), 0)
				end,
			}, Theme.motion.travel),
			Icon({
				name = "core",
				size = layout.drill,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				New("UIScale")({ Motion.popWhen(Store.coreCharge, 1.2) }),
			}),
		}),
	}

	-- The player's floor. It points at the shaft from outside it.
	local pin = New("Frame")({
		Name = "Pin",
		AnchorPoint = Vector2.new(1, 0.5),
		Size = UDim2.fromOffset(layout.pinWidth, layout.pinHeight),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Motion.animate({
			Position = function()
				local y = (Store.currentFloor() - 0.5) / COUNT
				return UDim2.new(0, -layout.inset - layout.pinHeight * 0.3, y, 0)
			end,
		}, Theme.motion.travel),
		New("UIScale")({ Motion.popWhen(Store.currentFloor, 1.3) }),
		New("Frame")({
			Name = "Arrow",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -layout.pinHeight * 0.06, 0.5, 0),
			Size = UDim2.fromOffset(layout.pinHeight * 0.55, layout.pinHeight * 0.55),
			Rotation = 45,
			BackgroundColor3 = floorColor,
			Shape.corner(3),
			Shape.outline(Theme.stroke.medium),
		}),
		New("Frame")({
			Name = "Body",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = floorColor,
			ZIndex = 2,
			Shape.corner(pinRadius),
			Shape.outline(Theme.stroke.medium),
			Shape.gloss(pinRadius),
		}),
		-- Covers the outline between the body and the arrow.
		New("Frame")({
			Name = "Join",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, layout.pinHeight * 0.12, 0.5, 0),
			Size = UDim2.fromOffset(layout.pinHeight * 0.3, layout.pinHeight * 0.4),
			BackgroundColor3 = floorColor,
			BorderSizePixel = 0,
			ZIndex = 3,
		}),
		Label({
			Text = function()
				return Text.fill(Strings.hud.depthGauge.short, { layer = Store.currentFloor() })
			end,
			size = layout.pinText,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 4,
		}),
	})

	local charge = New("Frame")({
		Name = "Charge",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(layout.width, layout.foot),
		BackgroundColor3 = Theme.colors.white,
		Active = true,
		Tooltip.attach(Strings.hud.depthGauge.charge),
		Shape.corner(layout.radius),
		Shape.fill(function()
			return if Store.coreCharge() >= 1 then Theme.fills.gold else Theme.fills.panel
		end),
		Shape.outline(Theme.stroke.thick),
		Shape.bevel(layout.radius, 0.35),
		New("UIScale")({
			Motion.breathe(function()
				return Store.coreCharge() >= 1
			end, 1.07),
		}),
		if layout.caption > 0
			then Label({
				Text = Strings.hud.depthGauge.charge,
				size = layout.caption,
				font = "bodyHeavy",
				color = Theme.colors.muted,
				Position = UDim2.fromOffset(0, 6),
				Size = UDim2.new(1, 0, 0, layout.caption + 2),
			})
			else nil,
		New("Frame")({
			Name = "Row",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(0, if layout.caption > 0 then layout.caption + 6 else 0),
			Size = UDim2.new(1, 0, 1, if layout.caption > 0 then -layout.caption - 8 else 0),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 4),
			}),
			Icon({ name = "bolt", size = layout.footText * 1.1, LayoutOrder = 1 }),
			Label({
				Text = function()
					return `{math.floor(Store.coreCharge() * 100)}%`
				end,
				size = layout.footText,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
			}),
		}),
	})

	return New("Frame")(Props.forward(props, {
		Name = "DepthGauge",
		BackgroundTransparency = 1,
		Size = UDim2.new(0, layout.width, 1, 0),

		New("Frame")({
			Name = "Shaft",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.new(0, layout.shaft, 1, -layout.foot - layout.footGap),
			BackgroundColor3 = Theme.colors.white,
			Shape.corner(layout.radius),
			Shape.fill(Theme.fills.panelDeep),
			Shape.outline(Theme.stroke.thick),

			New("Frame")({
				Name = "Inside",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(layout.inset, layout.inset),
				Size = UDim2.new(1, -2 * layout.inset, 1, -2 * layout.inset),
				New("Frame")({
					Name = "Layers",
					BackgroundTransparency = 1,
					Size = UDim2.fromScale(1, 1),
					New("UIListLayout")({ Padding = UDim.new(0, layout.gap) }),
					cells,
				}),
				drill,
				pin,
			}),
		}),
		charge,
	}))
end
