--!strict
--# selene: allow(mixed_table)
-- Store.tip: a small chip at the bottom of the screen, in the middle, with a light bulb and a few words of optional
-- advice. Tapping it puts it away. Lane places it at the bottom of the notices' column, above the build bar. See Tips
-- for how one is asked for.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hints = require("../../input/Hints")
local Icon = require("../components/Icon")
local KeyHint = require("../components/KeyHint")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Props = require("../Props")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Tips = require("../../state/Tips")
local TouchArea = require("../components/TouchArea")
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
	local function lineOf(): Store.TipLine?
		local tip = shown()
		return if tip then tip.line else nil
	end
	-- The picture of what goes in first or second.
	local function part(index: number): () -> string
		return function()
			local line = lineOf()
			return if line and line.inputs[index] then line.inputs[index] else "bulb"
		end
	end
	-- A + or arrow between the pictures, or the count after the last one, shown when `when` says so.
	local function sign(
		text: string | (Store.TipLine) -> string,
		order: number,
		when: ((Store.TipLine) -> boolean)?
	): any
		return Label({
			Name = "Sign",
			Text = function()
				local line = lineOf()
				if line == nil then
					return ""
				end
				return if type(text) == "function" then text(line) else text
			end,
			size = props.text,
			color = Theme.colors.ink,
			stroke = 0,
			font = "bodyHeavy",
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = order,
			Visible = function()
				local line = lineOf()
				return line ~= nil and (when == nil or when(line))
			end,
		})
	end
	-- What it says for how the player plays now, with a gap where a key goes.
	local function said(): string
		local tip = shown()
		if tip == nil then
			return ""
		end
		return if tip.said then Hints.words(tip.said, tip.action) else tip.text
	end
	-- The words before the key, or after it.
	local function words(name: string, index: number, order: number): any
		local function text(): string
			return (select(index, Hints.around(said())))
		end
		return Label({
			Name = name,
			Text = text,
			size = props.text,
			color = Theme.colors.ink,
			stroke = 0,
			font = "bodyHeavy",
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = order,
			Visible = function()
				return text() ~= ""
			end,
		})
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
		TouchArea.attach({ onActivated = Tips.dismiss }),
		-- In a frame of its own, so that the area that takes touches isn't laid out with it.
		New("Frame")({
			Name = "Inside",
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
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
			-- A recipe in pictures, when it has one: what goes in, then what comes out and how many.
			New("Frame")({
				Name = "Line",
				BackgroundTransparency = 1,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
				Visible = function()
					local tip = shown()
					return tip ~= nil and tip.line ~= nil
				end,
				New("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, height * 0.06),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Icon({ name = part(1), size = height * 0.72, LayoutOrder = 1 }),
				sign(Strings.inspect.plus, 2, function(line)
					return #line.inputs >= 2
				end),
				Icon({
					name = part(2),
					size = height * 0.72,
					LayoutOrder = 3,
					Visible = function()
						local line = lineOf()
						return line ~= nil and #line.inputs >= 2
					end,
				}),
				sign(Strings.inspect.arrow, 4),
				Icon({
					name = function()
						local line = lineOf()
						return if line then line.output else "bulb"
					end,
					size = height * 0.72,
					LayoutOrder = 5,
				}),
				sign(
					function(line)
						return Text.fill(Strings.tipChip.count, { count = line.count })
					end,
					6,
					function(line)
						return line.count > 1
					end
				),
			}),
			words("Words", 1, 3),
			KeyHint({
				action = function()
					local tip = shown()
					return if tip and Hints.hasKey(said()) then tip.action else nil
				end,
				size = props.text * 1.1,
				LayoutOrder = 4,
			}),
			words("After", 2, 5),
			-- Puts it away.
			Icon({
				name = "cross",
				size = height * 0.5,
				color = Theme.colors.ink,
				LayoutOrder = 6,
				New("UIScale")({ Scale = 0.9 }),
			}),
		}),
		Props.children(props),
		-- For a screen reader or a tooltip: what tapping does.
		New("StringValue")({ Name = "Hint", Value = Strings.tipChip.dismiss }),
	}))
end
