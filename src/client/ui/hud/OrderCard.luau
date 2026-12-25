--!strict
--# selene: allow(mixed_table)
-- The current Core Order: which of the layer's quests it is ("Quest 3/9", which opens the list of them), what to sell,
-- how far along it is, and what it unlocks. Once its target is met it waits, pulsing, for a tap that claims it; after a
-- layer's last one, a tap breaks through to the next layer, or, where that layer needs a Recore first, opens the Recore.
-- Until then a tap shows how to make it (`onActivated`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Anchors = require("../Anchors")
local CardGoals = require("./CardGoals")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Pressable = require("../components/Pressable")
local ProgressBar = require("../components/ProgressBar")
local Props = require("../Props")
local QuestLook = require("./QuestLook")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Tooltip = require("../components/Tooltip")
local TouchArea = require("../components/TouchArea")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Wording = require("../Wording")

export type Props = {
	compact: boolean,
	onActivated: () -> (),
	[any]: any,
}

local REGULAR = {
	width = 316,
	height = 132,
	pad = 10,
	tile = 78,
	heading = 16,
	title = 23,
	bar = 26,
	barText = 18,
	reward = 18,
	radius = 20,
}
local COMPACT = {
	width = 206,
	height = 74,
	pad = CardGoals.FULL.pad,
	tile = CardGoals.FULL.tile,
	heading = 0,
	title = CardGoals.FULL.title,
	bar = 17,
	barText = 13,
	reward = CardGoals.FULL.reward,
	radius = 14,
}

return function(props: Props): any
	local layout = if props.compact then COMPACT else REGULAR
	-- On a phone it is as wide as its goal needs.
	local function wide(): number
		return if props.compact then CardGoals.width(false) else layout.width
	end
	local pad, tile = layout.pad, layout.tile
	local right = tile + pad * 2 -- where the column beside the tile starts
	local titleTop = pad + (if layout.heading > 0 then layout.heading + 2 else 0)
	local barTop = titleTop + layout.title + 6
	local rewardTop = if props.compact then barTop + layout.bar + 5 else pad + tile + 6
	local rewardLeft = if props.compact then right + CardGoals.FULL.apart else pad + 4

	-- Goes up by one each time something counts towards it.
	local jumps = Vide.source(0)
	local lastProgress = 0
	Vide.effect(function()
		local order = Store.order()
		local progress = if order then order.progress else 0
		if progress > lastProgress then
			jumps(Vide.untrack(jumps) + 1)
		end
		lastProgress = progress
	end)

	-- "Quest 3/9", for the heading or the badge.
	local function questCount(): string
		local order = Store.order()
		if order == nil or order.total == nil or order.total == 0 then
			return ""
		end
		local number = math.clamp(order.number or 1, 1, order.total)
		return Text.fill(Strings.orders.count, { count = number, total = order.total })
	end

	local function text(get: (Store.Order) -> string): () -> string
		return function()
			local order = Store.order()
			return if order then get(order) else ""
		end
	end

	local function hasCount(): boolean
		return questCount() ~= ""
	end

	-- Which of the layer's quests this is. On a phone it only says it, centred under the tile and level with what the quest
	-- unlocks: it is far too small for a finger, and the button under the layers opens the list there. Otherwise it is a
	-- button of its own, over the card, that opens the list of them all.
	local which: any
	if props.compact then
		which = Label({
			Name = "Count",
			Text = questCount,
			size = layout.reward,
			Position = UDim2.fromOffset(0, rewardTop),
			Size = UDim2.fromOffset(right, layout.reward + 4),
			Visible = hasCount,
		})
	else
		local function openQuests()
			Store.openQuests(Store.deepestFloor())
		end
		which = New("TextButton")({
			Name = "Count",
			Text = "",
			AutoButtonColor = false,
			Selectable = false,
			Activated = openQuests,
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(right - 4, pad - 4),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, layout.heading + 8),
			ZIndex = 30,
			Visible = hasCount,
			Tooltip.attach(Strings.orders.countTip),
			TouchArea.attach({ onActivated = openQuests }),
			New("Frame")({
				Name = "Chip",
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				BackgroundColor3 = Theme.colors.ink,
				BackgroundTransparency = 0.35,
				ZIndex = 30,
				Shape.corner(Theme.radius.round),
				New("UIPadding")({
					PaddingLeft = UDim.new(0, 4),
					PaddingRight = UDim.new(0, 8),
				}),
				New("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 3),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Icon({ name = "list", size = layout.heading + 2, LayoutOrder = 1, ZIndex = 31 }),
				Label({
					Text = questCount,
					size = layout.heading,
					color = Theme.colors.gold,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromScale(0, 1),
					LayoutOrder = 2,
					ZIndex = 31,
				}),
			}),
		})
	end

	return Pressable(Props.forward(props, {
		Name = "OrderCard",
		Size = if props.compact
			then function()
				return UDim2.fromOffset(wide(), layout.height)
			end
			else UDim2.fromOffset(layout.width, layout.height),
		onActivated = function()
			QuestLook.press(props.onActivated)
		end,
		radius = layout.radius,
		lip = if props.compact then 5 else 7,
		fill = QuestLook.fill,
		breathe = QuestLook.waiting,
		tooltip = QuestLook.tooltip,
		modifier = {
			Anchors.set("order"),
			QuestLook.pop(),
		},

		New("Frame")({
			Name = "Tile",
			Position = UDim2.fromOffset(pad, pad),
			Size = UDim2.fromOffset(tile, tile),
			BackgroundColor3 = Theme.colors.white,
			Shape.corner(layout.radius - 6),
			Shape.fill(Theme.fills.panelDeep),
			Shape.outline(Theme.stroke.thin),
			Icon({
				name = QuestLook.icon,
				size = tile * 0.8,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			}),
		}),

		which,
		Label({
			Name = "Title",
			Text = text(function(order)
				return CardGoals.title(order, Store.questPhase())
			end),
			size = layout.title,
			-- Smaller to fit, and smoothly so as the card breathes.
			shrink = function()
				return wide() - right - pad
			end,
			Position = UDim2.fromOffset(right, titleTop),
			Size = UDim2.new(1, -right - pad, 0, layout.title + 3),
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
		ProgressBar({
			Name = "Progress",
			Position = UDim2.fromOffset(right + 2, barTop),
			Size = UDim2.new(1, -right - pad - 4, 0, layout.bar),
			Visible = function()
				return not QuestLook.waiting()
			end,
			textSize = layout.barText,
			New("UIScale")({ Motion.popWhen(jumps, 1.1) }),
			fill = QuestLook.barFill,
			progress = QuestLook.share,
			text = QuestLook.count,
		}),

		-- In place of the bar while it waits: the button to press. The whole card presses it. It starts at the bar's top
		-- and stays in from the card's edge, so that breathing it never reaches the title or the edge.
		New("Frame")({
			Name = "Claim",
			Position = UDim2.fromOffset(right + 4, barTop),
			Size = UDim2.new(1, -right - pad - 8, 0, layout.bar + 2),
			BackgroundColor3 = Theme.colors.white,
			Visible = QuestLook.waiting,
			Anchors.set("orderClaim"),
			Shape.corner(Theme.radius.round),
			Shape.fill(QuestLook.buttonFill),
			Shape.outline(Theme.stroke.thin),
			-- Gently, as the card breathes too, so it stays inside it.
			New("UIScale")({ Motion.breathe(QuestLook.waiting, 1.04) }),
			Label({
				Text = QuestLook.button,
				size = layout.barText + 2,
				-- Sized from its words, not by TextScaled, so that it grows and shrinks smoothly as it breathes.
				shrink = function()
					return wide() - right - pad - 20
				end,
				Size = UDim2.fromScale(1, 1),
			}),
		}),

		New("Frame")({
			Name = "Reward",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(rewardLeft, rewardTop),
			-- Hidden when there is nothing to say, rather than a picture with no words beside it.
			Visible = function()
				local order = Store.order()
				if order == nil then
					return false
				elseif order.recoreFor then
					return (order.shards or 0) > 0
				end
				return order.ready == true or order.recore == true or order.rewardKey ~= nil or order.sparks ~= nil
			end,
			-- Kept inside the card, so it never runs into whatever is beside it.
			Size = UDim2.new(1, -rewardLeft - pad, 0, layout.reward + 4),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 5),
			}),
			Icon({
				name = function()
					local order = Store.order()
					if order and order.recore then
						return "recore"
					elseif order and order.ready then
						return "core"
					elseif order == nil or order.rewardKey == nil then
						return "sparks"
					end
					local _, icon = Wording.reward(order.rewardKey)
					return icon
				end,
				size = layout.reward + 4,
				LayoutOrder = 1,
			}),
			Label({
				Text = text(function(order)
					if props.compact then
						return CardGoals.reward(order)
					elseif order.recoreFor then
						return Wording.shards(order.shards or 0)
					elseif order.ready or order.recore then
						return Text.fill(Strings.orders.breakThroughTo, { name = QuestLook.nextName() })
					elseif order.rewardKey == nil then
						return if order.sparks then Wording.sparks(order.sparks) else ""
					end
					return Wording.unlocks(order.rewardKeys or { order.rewardKey })
				end),
				size = layout.reward,
				color = Theme.colors.mint,
				-- Smaller, rather than longer than the card.
				shrink = function()
					return wide() - rewardLeft - pad - layout.reward - 9
				end,
				TextXAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -(layout.reward + 4) - 5, 1, 0),
				LayoutOrder = 2,
				New("UITextSizeConstraint")({ MaxTextSize = layout.reward }),
			}),
		}),
		QuestLook.flash(layout.radius),
		Props.children(props),
	}))
end
