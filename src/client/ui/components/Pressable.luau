--!strict
--# selene: allow(mixed_table)
-- The base of every button: a chunky face on a darker lip. It sinks and squashes when pressed, swells on hover, gets
-- an outline when selected with a gamepad, and can have a tooltip. Children go on the face.
--   Pressable { fill = Theme.fills.green, onActivated = fn, Size = ..., children... }

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Motion = require("../Motion")
local New = require("../New")
local Props = require("../Props")
local Shape = require("./Shape")
local Theme = require("../Theme")
local Tooltip = require("./Tooltip")
local Vide = require(ReplicatedStorage.Packages.Vide)

export type Props = {
	onActivated: () -> (),
	fill: (Theme.Fill | () -> Theme.Fill)?,
	radius: number?,
	stroke: number?,
	strokeColor: (Color3 | () -> Color3)?,
	-- How far the face stands up. 0 for flat.
	lip: number?,
	disabled: (() -> boolean)?,
	-- Draws the eye to the button while true.
	breathe: (() -> boolean)?,
	tooltip: (string | () -> string?)?,
	-- For the button itself rather than its face, such as a Vide action.
	modifier: any,
	[any]: any,
}

local PRESSED = 0.92
local HOVERED = 1.05

-- Drawn around whatever the gamepad has selected.
local function selectionImage(radius: number): any
	return New("Frame")({
		Name = "Selection",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(-7, -7),
		Size = UDim2.new(1, 14, 1, 14),
		Shape.corner(radius + 7),
		Shape.outline(4, Theme.colors.gold),
	})
end

return function(props: Props): any
	local radius = props.radius or Theme.radius.medium
	local lip = props.lip or 6
	local baseFill: any = props.fill or Theme.fills.blue
	local state = Vide.source(Enum.GuiState.Idle)

	local function disabled(): boolean
		return props.disabled ~= nil and props.disabled()
	end

	local function fill(): Theme.Fill
		if disabled() then
			return Theme.fills.disabled
		end
		return if type(baseFill) == "function" then baseFill() else baseFill
	end

	local function pressed(): boolean
		return state() == Enum.GuiState.Press and not disabled()
	end

	local function hovered(): boolean
		return state() == Enum.GuiState.Hover and not disabled()
	end

	local function info(): TweenInfo
		return if state() == Enum.GuiState.Press then Theme.motion.press else Theme.motion.release
	end

	return New("TextButton")(Props.forward(props, {
		Name = "Button",
		BackgroundTransparency = 1,
		Text = "",
		SelectionImageObject = selectionImage(radius),

		Activated = function()
			if not disabled() then
				props.onActivated()
			end
		end,

		Vide.changed("GuiState", state),
		Tooltip.attach(props.tooltip),
		props.modifier,

		New("Frame")({
			Name = "Body",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,

			New("UIScale")({
				Name = "Squash",
				Motion.animate({
					Scale = function()
						return if pressed() then PRESSED elseif hovered() then HOVERED else 1
					end,
				}, info),
			}),

			New("Frame")({
				Name = "Breathing",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,

				if props.breathe then New("UIScale")({ Motion.breathe(props.breathe, 1.05) }) else nil,

				New("Frame")({
					Name = "Lip",
					Size = UDim2.fromScale(1, 1),
					BackgroundColor3 = function()
						return fill().lip
					end,
					Shape.corner(radius),
					Shape.outline(props.stroke or Theme.stroke.thick, props.strokeColor),
				}),

				New("Frame")({
					Name = "Face",
					ZIndex = 2,
					Size = UDim2.new(1, 0, 1, -lip),
					BackgroundColor3 = Theme.colors.white,
					Motion.animate({
						Position = function()
							return UDim2.fromOffset(0, if pressed() then math.floor(lip * 0.7) else 0)
						end,
					}, info),
					Shape.corner(radius),
					Shape.fill(fill),
					Shape.gloss(radius),
					Shape.bevel(radius),

					New("Frame")({
						Name = "Content",
						-- Above the bevel.
						ZIndex = 6,
						BackgroundTransparency = 1,
						Size = UDim2.fromScale(1, 1),
						Props.children(props),
					}),
				}),
			}),
		}),
	}))
end
