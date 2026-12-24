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
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Pressable = require("../components/Pressable")
local ProgressBar = require("../components/ProgressBar")
local Props = require("../Props")
local Quests = require(script.Parent.Parent.Parent.play.Quests)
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

local CELEBRATION_SECONDS = 1.6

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
	local rewardLeft = if props.compact then right else pad + 4

	-- True for a moment after each order, so there's time to see it finish.
	local celebrating = Vide.source(false)
	local flash: Frame
	local completed = Store.ordersCompleted()
	Vide.effect(function()
		local count = Store.ordersCompleted()
		if count == completed then
			return
		end
		completed = count
		celebrating(true)
		flash.BackgroundTransparency = 0
		Motion.tween(flash, Theme.motion.flash, { BackgroundTransparency = 1 })
		task.delay(CELEBRATION_SECONDS, function()
			if completed == count then
				celebrating(false)
			end
		end)
	end)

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

	local function ready(): boolean
		local order = Store.order()
		return order ~= nil and order.ready == true
	end

	local function claimable(): boolean
		local order = Store.order()
		return order ~= nil and order.claimable == true
	end

	-- The layer's quests are all done, and the way on is a Recore.
	local function recore(): boolean
		local order = Store.order()
		return order ~= nil and order.recore == true
	end

	-- Waiting for the player: to claim it, to break through, or to Recore.
	local function waiting(): boolean
		return (claimable() or ready() or recore()) and not celebrating()
	end

	-- "Quest 3/9", for the heading or the badge.
	local function questCount(): string
		local order = Store.order()
		if order == nil or order.total == nil or order.total == 0 then
			return ""
		end
		local number = math.clamp(order.number or 1, 1, order.total)
		return Text.fill(Strings.orders.count, { count = number, total = order.total })
	end

	-- The name of the layer that is ready, and what is said for it.
	local function nextName(): string
		local order = Store.order()
		local layer = order and order.nextLayer
		local words = layer and Strings.layers[layer]
		return if words then words.name else ""
	end

	local function activate()
		if claimable() then
			Quests.claim()
		elseif ready() then
			Quests.breakThrough()
		elseif recore() then
			Store.openScreen("recore")
		else
			props.onActivated()
		end
	end

	local function text(get: (Store.Order) -> string): () -> string
		return function()
			local order = Store.order()
			return if order then get(order) else ""
		end
	end

	flash = New("Frame")({
		Name = "Flash",
		BackgroundColor3 = Theme.colors.white,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Shape.corner(layout.radius),
	})

	-- Which of the layer's quests this is. A button of its own, over the card: it opens the list of them all. On a phone
	-- it only says it: it is far too small for a finger, and the button under the layers opens the list there.
	local which = {
		Name = "Count",
		BackgroundTransparency = 1,
		Position = if layout.heading > 0
			then UDim2.fromOffset(right - 4, pad - 4)
			else UDim2.fromOffset(pad - 3, pad + tile - 13),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, if layout.heading > 0 then layout.heading + 8 else 16),
		ZIndex = 30,
		Visible = function()
			return questCount() ~= ""
		end,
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
				PaddingRight = UDim.new(0, if layout.heading > 0 then 8 else 5),
			}),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 3),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			if layout.heading > 0
				then Icon({ name = "list", size = layout.heading + 2, LayoutOrder = 1, ZIndex = 31 })
				else nil,
			Label({
				Text = questCount,
				size = if layout.heading > 0 then layout.heading else 13,
				color = Theme.colors.gold,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
				ZIndex = 31,
			}),
		}),
	} :: { [any]: any }
	if props.compact then
		which = New("Frame")(which)
	else
		local function openQuests()
			Store.openQuests(Store.deepestFloor())
		end
		which.Text = ""
		which.AutoButtonColor = false
		which.Selectable = false
		which.Activated = openQuests
		table.insert(which, Tooltip.attach(Strings.orders.countTip))
		table.insert(which, TouchArea.attach({ onActivated = openQuests }))
		which = New("TextButton")(which)
	end

	return Pressable(Props.forward(props, {
		Name = "OrderCard",
		Size = if props.compact
			then function()
				return UDim2.fromOffset(wide(), layout.height)
			end
			else UDim2.fromOffset(layout.width, layout.height),
		onActivated = activate,
		radius = layout.radius,
		lip = if props.compact then 5 else 7,
		fill = function()
			if celebrating() then
				return Theme.fills.green
			end
			return if waiting() then Theme.fills.gold else Theme.fills.panel
		end,
		breathe = waiting,
		tooltip = function(): string?
			if claimable() then
				return Strings.orders.claimTip
			elseif recore() then
				return Strings.orders.recoreTip
			elseif ready() then
				return Text.fill(Strings.orders.breakThroughTip, { name = nextName() })
			end
			return Strings.hud.orderCard.hint
		end,
		modifier = {
			Anchors.set("order"),
			New("UIScale")({ Motion.popWhen(Store.ordersCompleted, 1.08) }),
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
				name = function()
					local order = Store.order()
					if order == nil then
						return "gem"
					end
					return if order.recoreFor == "beacon"
						then "star_beacon"
						elseif order.recore then "recore"
						elseif order.ready then "core"
						else order.itemId
				end,
				size = tile * 0.8,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			}),
		}),

		which,
		Label({
			Name = "Title",
			Text = text(function(order)
				if celebrating() then
					return Strings.orders.complete
				end
				return CardGoals.title(order)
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
				return not waiting()
			end,
			textSize = layout.barText,
			New("UIScale")({ Motion.popWhen(jumps, 1.1) }),
			fill = function()
				return if celebrating() then Theme.fills.green else Theme.fills.progress
			end,
			progress = function()
				local order = Store.order()
				return if order then order.progress / math.max(order.goal, 1) else 0
			end,
			text = text(function(order)
				local count = math.min(order.progress, order.goal)
				return Text.fill(
					Strings.hud.orderCard.progress,
					{ count = NumberFormat.commas(count), target = NumberFormat.commas(order.goal) }
				)
			end),
		}),

		-- In place of the bar while it waits: the button to press. The whole card presses it. It starts at the bar's top
		-- and stays in from the card's edge, so that breathing it never reaches the title or the edge.
		New("Frame")({
			Name = "Claim",
			Position = UDim2.fromOffset(right + 4, barTop),
			Size = UDim2.new(1, -right - pad - 8, 0, layout.bar + 2),
			BackgroundColor3 = Theme.colors.white,
			Visible = waiting,
			Anchors.set("orderClaim"),
			Shape.corner(Theme.radius.round),
			Shape.fill(function()
				return if ready() or recore() then Theme.fills.pink else Theme.fills.green
			end),
			Shape.outline(Theme.stroke.thin),
			-- Gently, as the card breathes too, so it stays inside it.
			New("UIScale")({ Motion.breathe(waiting, 1.04) }),
			Label({
				Text = function()
					if recore() then
						return Strings.orders.recoreButton
					end
					return if ready() then Strings.orders.breakThrough else Strings.orders.claim
				end,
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
			-- Hidden for a quest that unlocks nothing, rather than a padlock with no words beside it.
			Visible = function()
				local order = Store.order()
				if order == nil then
					return false
				elseif order.recoreFor then
					return (order.shards or 0) > 0
				end
				return order.ready == true or order.recore == true or order.rewardKey ~= nil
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
						return "lock"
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
						return Text.fill(Strings.orders.breakThroughTo, { name = nextName() })
					elseif order.rewardKey == nil then
						return ""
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
		flash,
		Props.children(props),
	}))
end
