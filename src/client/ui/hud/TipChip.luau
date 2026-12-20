--!strict
--# selene: allow(mixed_table)
-- Store.tip: a small chip at the bottom of the screen, in the middle, with a light bulb and a few words of optional
-- advice. Tapping it puts it away. Lane places it at the bottom of the notices' column, above the build bar. See Tips
-- for how one is asked for.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Props = require("../Props")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../Theme")
local Tips = require("../../state/Tips")
local Vide = require(ReplicatedStorage.Packages.Vide)

export type Props = {
	height: number,
	-- The size of its words.
	text: number,
	-- How big it is drawn: 0 while it isn't showing.
	scale: () -> number,
	[any]: any,
}

-- Light, like advice, rather than loud like a reward.
local FILL: Theme.Fill = {
	top = Color3.fromHex("#fff7c2"),
	bottom = Color3.fromHex("#ffd75e"),
	lip = Color3.fromHex("#b98a12"),
}

return function(props: Props): any
	local height = props.height
	-- The last one, which stays while the chip leaves.
	local shown = Vide.source(nil :: Store.Tip?)
	Vide.effect(function()
		local tip = Store.tip()
		if tip then
			shown(tip)
		end
	end)
	local function present(): boolean
		return props.scale() > 0
	end
	return New("TextButton")(Props.forward(props, {
		Name = "Tip",
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, height),
		BackgroundColor3 = Theme.colors.white,
		Visible = Motion.linger(present, Theme.motion.panelOut.Time),
		Activated = Tips.dismiss,
		ZIndex = 3,
		Shape.corner(Theme.radius.round),
		Shape.fill(FILL),
		Shape.outline(Theme.stroke.medium),
		New("UIScale")({
			Motion.animate({ Scale = props.scale }, function()
				return if present() then Theme.motion.panelIn else Theme.motion.panelOut
			end),
		}),
		New("UIPadding")({
			PaddingLeft = UDim.new(0, height * 0.16),
			PaddingRight = UDim.new(0, height * 0.2),
		}),
		New("UIListLayout")({
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, height * 0.16),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Icon({ name = "bulb", size = height * 0.8, LayoutOrder = 1 }),
		Label({
			Name = "Words",
			Text = function()
				local tip = shown()
				return if tip then tip.text else ""
			end,
			size = props.text,
			color = Theme.colors.ink,
			stroke = 0,
			font = "bodyHeavy",
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
		}),
		-- Puts it away.
		Icon({
			name = "cross",
			size = height * 0.5,
			color = Theme.colors.ink,
			LayoutOrder = 3,
			New("UIScale")({ Scale = 0.9 }),
		}),
		Props.children(props),
		-- For a screen reader or a tooltip: what tapping does.
		New("StringValue")({ Name = "Hint", Value = Strings.tipChip.dismiss }),
	}))
end
