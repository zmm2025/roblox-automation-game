--!strict
--# selene: allow(mixed_table)
-- Under the Core Quest: the Rush Quest, if there is one. What to sell and how many, how far along it is, a bar of the
-- time left that drains, and the reward. When it ends the card itself turns into the result for a few seconds: done in
-- time, it bursts green with what it paid; out of time, it goes grey and says so. Then it goes. There is never a second
-- box for the result. Tapping it shows how to make what it asks for.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardGoals = require("./CardGoals")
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
local TouchArea = require("../components/TouchArea")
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
	pad = CardGoals.RUSH.pad,
	tile = CardGoals.RUSH.tile,
	heading = 0,
	title = CardGoals.RUSH.title,
	bar = 15,
	barText = 13,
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
	-- On a phone it is as wide as the Core Quest card, which is as wide as the longer goal needs.
	local function wide(): number
		return if props.compact then CardGoals.width(false) else layout.width
	end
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
	local function missed(): boolean
		local rush = shown()
		return rush ~= nil and rush.missed == true
	end
	-- Showing how it ended, in place of what it asked for.
	local function ended(): boolean
		return won() or missed()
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
		Size = if props.compact
			then function()
				return UDim2.fromOffset(wide(), layout.height)
			end
			else UDim2.fromOffset(layout.width, layout.height),
		BackgroundColor3 = Theme.colors.white,
		Shape.corner(layout.radius),
		Shape.fill(function()
			return if won() then Theme.fills.green elseif missed() then Theme.fills.disabled else Theme.fills.orange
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
					return if rush == nil
						then "clock"
						elseif rush.won then "trophy"
						elseif rush.missed then "clock"
						else rush.item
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
				Visible = function()
					return not ended()
				end,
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
				if rush.won then
					return Strings.orders.rush.won
				elseif rush.missed then
					return Strings.orders.rush.missed
				end
				return Text.fill(
					Strings.orders.rush.start,
					{ count = rush.count, item = nameOf(rush.item), time = NumberFormat.time(rush.secondsLeft) }
				)
			end),
			size = layout.title,
			shrink = function()
				return wide() - right - pad
			end,
			Position = function()
				-- Where the heading was, once it has ended: the result goes under it.
				return UDim2.fromOffset(right, if ended() then pad else titleTop)
			end,
			Size = UDim2.new(1, -right - pad, 0, layout.title + 2),
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
		ProgressBar({
			Name = "Progress",
			Position = UDim2.fromOffset(right + 2, barTop),
			Size = UDim2.new(1, -right - pad - 4, 0, layout.bar),
			Visible = function()
				return not ended()
			end,
			textSize = layout.barText,
			fill = function()
				return if won() then Theme.fills.green else Theme.fills.progress
			end,
			progress = function()
				local rush = shown()
				return if rush then rush.sold / math.max(rush.count, 1) else 0
			end,
			text = text(function(rush)
				return Text.fill(Strings.orders.rush.progress, {
					count = NumberFormat.commas(math.min(rush.sold, rush.count)),
					target = NumberFormat.commas(rush.count),
				})
			end),
		}),
		-- How it ended: what it paid, a pill each, or that the time ran out.
		New("Frame")({
			Name = "Result",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(right, if layout.heading > 0 then pad + layout.title + 8 else barTop - 2),
			Size = UDim2.new(1, -right - pad, 0, layout.bar + 4),
			Visible = ended,
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 5),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			function()
				local rush = shown()
				if rush == nil or not (rush.won or rush.missed) then
					return {}
				end
				local pills: { { icon: string, text: string } } = {}
				if rush.won then
					table.insert(pills, { icon = "coin", text = NumberFormat.cash(rush.paidCash or rush.cash) })
					local sparks = rush.paidSparks or rush.sparks
					if sparks > 0 then
						table.insert(
							pills,
							{ icon = "sparks", text = Text.fill(Strings.orders.rush.sparksShort, { count = sparks }) }
						)
					end
				else
					table.insert(pills, { icon = "clock", text = Strings.orders.rush.missedNote })
				end
				local made = {}
				for index, pill in pills do
					table.insert(
						made,
						New("Frame")({
							Name = "Pill",
							LayoutOrder = index,
							AutomaticSize = Enum.AutomaticSize.X,
							Size = UDim2.fromScale(0, 1),
							BackgroundColor3 = Theme.colors.ink,
							BackgroundTransparency = 0.45,
							Shape.corner(Theme.radius.round),
							New("UIPadding")({ PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 8) }),
							New("UIListLayout")({
								FillDirection = Enum.FillDirection.Horizontal,
								VerticalAlignment = Enum.VerticalAlignment.Center,
								Padding = UDim.new(0, 3),
								SortOrder = Enum.SortOrder.LayoutOrder,
							}),
							Icon({ name = pill.icon, size = layout.bar, LayoutOrder = 1 }),
							Label({
								Text = pill.text,
								size = layout.barText + 1,
								AutomaticSize = Enum.AutomaticSize.X,
								Size = UDim2.fromScale(0, 1),
								LayoutOrder = 2,
							}),
						})
					)
				end
				return made
			end,
		}),
		if layout.reward > 0
			then Label({
				Name = "Reward",
				Visible = function()
					return not ended()
				end,
				Text = text(function(rush)
					local template = if rush.sparks == 1
						then Strings.orders.rush.rewardOne
						else Strings.orders.rush.reward
					return Text.fill(template, { cash = NumberFormat.cash(rush.cash), sparks = rush.sparks })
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
			Visible = function()
				return not ended()
			end,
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
				TouchArea.mark(),
				Tooltip.attach(function()
					return if ended() then nil else Strings.hud.orderCard.hint
				end),
			})
			else nil,
		Props.children(props),
	}))
end
