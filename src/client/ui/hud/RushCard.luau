--!strict
--# selene: allow(mixed_table)
-- Under the Core Quest: the Rush Quest, if there is one. What to sell and how many, how far along it is, a bar of the
-- time left that drains, and the reward. Done in time, it bursts green; out of time, it just goes. Tapping it shows how
-- to make what it asks for.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local ProgressBar = require("../components/ProgressBar")
local Props = require("../Props")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Tooltip = require("../components/Tooltip")
local Vide = require(ReplicatedStorage.Packages.Vide)

export type Props = {
	compact: boolean,
	onActivated: (() -> ())?,
	[any]: any,
}

local REGULAR = {
	width = 258,
	height = 104,
	pad = 8,
	tile = 50,
	heading = 15,
	title = 19,
	bar = 22,
	barText = 15,
	timer = 8,
	reward = 15,
	radius = 16,
}
local COMPACT = {
	width = 206,
	height = 62,
	pad = 5,
	tile = 30,
	heading = 0,
	title = 13,
	bar = 15,
	barText = 11,
	timer = 5,
	reward = 0,
	radius = 12,
}

-- The timer turns red near the end.
local HURRY_SECONDS = 30

-- What it asks for: an item, or any of a kind, such as any Gem.
local function nameOf(item: string): string
	local tag = (Strings.tags :: any)[item]
	if tag then
		return Text.fill(Strings.orders.rush.anyTag, { tag = tag })
	end
	local strings = (Strings.items :: any)[item]
	return if strings then strings.name else item
end

return function(props: Props): any
	local layout = if props.compact then COMPACT else REGULAR
	local pad, tile = layout.pad, layout.tile
	local right = tile + pad * 2
	local titleTop = pad + (if layout.heading > 0 then layout.heading + 1 else 0)
	local barTop = titleTop + layout.title + 4
	local timerTop = layout.height - pad - layout.timer

	-- The last one, which stays while the card goes.
	local shown = Vide.source(nil :: Store.Rush?)
	Vide.effect(function()
		local rush = Store.rush()
		if rush then
			shown(rush)
		end
	end)
	local function text(get: (Store.Rush) -> string): () -> string
		return function()
			local rush = shown()
			return if rush then get(rush) else ""
		end
	end
	local function won(): boolean
		local rush = shown()
		return rush ~= nil and rush.won == true
	end

	local flash: Frame = New("Frame")({
		Name = "Flash",
		BackgroundColor3 = Theme.colors.white,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Shape.corner(layout.radius),
	})
	Vide.effect(function()
		if won() then
			flash.BackgroundTransparency = 0
			Motion.tween(flash, Theme.motion.flash, { BackgroundTransparency = 1 })
		end
	end)

	return New("Frame")(Props.forward(props, {
		Name = "RushCard",
		Size = UDim2.fromOffset(layout.width, layout.height),
		BackgroundColor3 = Theme.colors.white,
		Shape.corner(layout.radius),
		Shape.fill(function()
			return if won() then Theme.fills.green else Theme.fills.orange
		end),
		Shape.outline(Theme.stroke.medium),
		New("UIScale")({ Motion.popWhen(won, 1.15) }),

		New("Frame")({
			Name = "Tile",
			Position = UDim2.fromOffset(pad, pad),
			Size = UDim2.fromOffset(tile, tile),
			BackgroundColor3 = Theme.colors.white,
			Shape.corner(layout.radius - 6),
			Shape.fill(Theme.fills.panelDeep),
			Shape.outline(Theme.stroke.thin),
			Icon({
				name = function()
					local rush = shown()
					return if rush == nil then "clock" elseif rush.won then "trophy" else rush.item
				end,
				size = tile * 0.8,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			}),
		}),

		if layout.heading > 0
			then Label({
				Name = "Heading",
				Text = Strings.orders.rush.title,
				size = layout.heading,
				color = Theme.colors.gold,
				Position = UDim2.fromOffset(right, pad - 2),
				Size = UDim2.new(1, -right - pad, 0, layout.heading + 3),
				TextXAlignment = Enum.TextXAlignment.Left,
			})
			else nil,
		Label({
			Name = "Title",
			Text = text(function(rush)
				return Text.fill(
					Strings.orders.rush.start,
					{ count = rush.count, item = nameOf(rush.item), time = NumberFormat.time(rush.secondsLeft) }
				)
			end),
			size = layout.title,
			fit = true,
			Position = UDim2.fromOffset(right, titleTop),
			Size = UDim2.new(1, -right - pad, 0, layout.title + 2),
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
		ProgressBar({
			Name = "Progress",
			Position = UDim2.fromOffset(right + 2, barTop),
			Size = UDim2.new(1, -right - pad - 4, 0, layout.bar),
			textSize = layout.barText,
			fill = function()
				return if won() then Theme.fills.green else Theme.fills.progress
			end,
			progress = function()
				local rush = shown()
				return if rush then rush.sold / math.max(rush.count, 1) else 0
			end,
			text = text(function(rush)
				return Text.fill(
					Strings.orders.rush.progress,
					{ count = math.min(rush.sold, rush.count), target = rush.count }
				)
			end),
		}),
		if layout.reward > 0
			then Label({
				Name = "Reward",
				Text = text(function(rush)
					return Text.fill(
						Strings.orders.rush.reward,
						{ cash = NumberFormat.cash(rush.cash), sparks = rush.sparks }
					)
				end),
				size = layout.reward,
				color = Theme.colors.mint,
				-- Under the bar as well as the picture: it is wider than the picture and would run over the bar's end.
				Position = UDim2.fromOffset(pad + 2, math.max(pad + tile + 2, barTop + layout.bar + 1)),
				Size = UDim2.new(1, -pad * 2, 0, layout.reward + 2),
				TextXAlignment = Enum.TextXAlignment.Left,
			})
			else nil,

		-- The time left, draining from the right.
		New("Frame")({
			Name = "Timer",
			BackgroundColor3 = Theme.colors.track,
			Position = UDim2.fromOffset(pad, timerTop),
			Size = UDim2.new(1, -pad * 2, 0, layout.timer),
			Shape.corner(Theme.radius.round),
			New("Frame")({
				Name = "Left",
				BorderSizePixel = 0,
				BackgroundColor3 = function()
					local rush = shown()
					return if rush and rush.secondsLeft <= HURRY_SECONDS then Theme.colors.danger else Theme.colors.gold
				end,
				Motion.animate({
					Size = function()
						local rush = shown()
						local share = if rush then rush.secondsLeft / math.max(rush.seconds, 1) else 0
						return UDim2.fromScale(math.clamp(share, 0, 1), 1)
					end,
				}, Theme.motion.bar),
				Shape.corner(Theme.radius.round),
			}),
		}),
		flash,
		-- The whole card is a button, over everything else on it.
		if props.onActivated
			then New("TextButton")({
				Name = "Tap",
				BackgroundTransparency = 1,
				Text = "",
				Size = UDim2.fromScale(1, 1),
				ZIndex = 20,
				Activated = props.onActivated,
				Tooltip.attach(function()
					return if won() then nil else Strings.hud.orderCard.hint
				end),
			})
			else nil,
		Props.children(props),
	}))
end
