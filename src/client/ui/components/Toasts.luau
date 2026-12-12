--!strict
--# selene: allow(mixed_table)
-- The stack of toasts in Store.toasts.
--   Toasts { height = 46, Position = ... }

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Chip = require("./Chip")
local Icon = require("./Icon")
local Label = require("./Label")
local Motion = require("../Motion")
local New = require("../New")
local Props = require("../Props")
local Store = require("../../state/Store")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)

export type Props = {
	height: number,
	[any]: any,
}

local FILLS: { [string]: Theme.Fill } = {
	info = Theme.fills.blue,
	success = Theme.fills.green,
	rare = Theme.fills.gold,
	warning = Theme.fills.red,
}

-- A rare find's toast, by its variant: each in its own colour, and bigger the rarer it is, so that a Golden never looks
-- like a Shiny.
local VARIANTS: { [string]: { fill: Theme.Fill, scale: number } } = {
	shiny = {
		fill = { top = Color3.fromHex("#b5fbff"), bottom = Color3.fromHex("#22c3d6"), lip = Color3.fromHex("#0d6f85") },
		scale = 1,
	},
	golden = { fill = Theme.fills.gold, scale = 1.3 },
	prismatic = { fill = Theme.fills.pink, scale = 1.5 },
	voidheart = { fill = Theme.fills.purple, scale = 1.65 },
}

local LEAVE_SECONDS = Theme.motion.panelOut.Time + 0.02

local function Toast(toast: () -> Store.Toast, baseHeight: number, present: () -> boolean): any
	local icon = toast().icon
	local style = VARIANTS[toast().variant or ""]
	local height = baseHeight * (if style then style.scale else 1)
	return New("Frame")({
		Name = "Toast",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, height),
		LayoutOrder = toast().id,

		Chip({
			height = height,
			fill = if style then style.fill else FILLS[toast().tone],
			stroke = Theme.stroke.thick,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),

			New("UIScale")({
				Motion.animate({
					Scale = function()
						return if present() then 1 else 0
					end,
				}, function()
					return if present() then Theme.motion.panelIn else Theme.motion.panelOut
				end),
			}),

			if icon then Icon({ name = icon, size = height * 0.74, LayoutOrder = 1 }) else nil,
			Label({
				Text = function()
					return toast().text
				end,
				size = height * 0.5,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
			}),
			Label({
				Text = function()
					return `×{toast().count}`
				end,
				size = height * 0.5,
				color = Theme.colors.mint,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 3,
				Visible = function()
					return toast().count > 1
				end,
				New("UIScale")({
					Motion.popWhen(function()
						return toast().count
					end, 1.4),
				}),
			}),
		}),
	})
end

return function(props: Props): any
	return New("Frame")(Props.forward(props, {
		Name = "Toasts",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(520, props.height * 2 + 8),
		New("UIListLayout")({
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 8),
		}),
		Vide.indexes(Store.toasts, function(toast: any, _: any, present: any): any
			return Toast(toast, props.height, present), LEAVE_SECONDS
		end),
		Props.children(props),
	}))
end
