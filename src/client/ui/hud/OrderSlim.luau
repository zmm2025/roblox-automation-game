--!strict
--# selene: allow(mixed_table)
-- The Core Quest in one slim line, where the card is while building: what to sell, and how far along it is. Build mode
-- needs the room the whole card takes, but the quest is what the building is for, so it stays in sight. Pressing it
-- does what pressing the card does: claims a quest that is done, breaks through when the layer is, and otherwise
-- `onActivated`.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudLayout = require("../HudLayout")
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
local Wording = require("../Wording")

export type Props = {
	compact: boolean,
	onActivated: () -> (),
	[any]: any,
}

return function(props: Props): any
	local look = HudLayout.of(props.compact).order
	local width, height = look.width, look.slim
	local lip = if props.compact then 3 else 4
	local face = height - lip
	local icon = math.floor(face * 0.8)
	local pad = math.floor(face * 0.14)
	local bar = math.floor(width * 0.34)
	local textSize = if props.compact then 13 else 18
	local left = pad + icon + pad

	local function ready(): boolean
		local order = Store.order()
		return order ~= nil and order.ready == true
	end
	local function claimable(): boolean
		local order = Store.order()
		return order ~= nil and order.claimable == true
	end
	local function recore(): boolean
		local order = Store.order()
		return order ~= nil and order.recore == true
	end
	-- Waiting for the player: to claim it, to break through, or to Recore.
	local function waiting(): boolean
		return claimable() or ready() or recore()
	end
	local function nextName(): string
		local order = Store.order()
		local layer = order and order.nextLayer
		local words = layer and Strings.layers[layer]
		return if words then words.name else ""
	end
	local function progress(): number
		local order = Store.order()
		return if order then order.progress else 0
	end

	return Pressable(Props.forward(props, {
		Name = "OrderSlim",
		Size = UDim2.fromOffset(width, height),
		onActivated = function()
			if claimable() then
				Quests.claim()
			elseif ready() then
				Quests.breakThrough()
			elseif recore() then
				Store.openScreen("recore")
			else
				props.onActivated()
			end
		end,
		radius = face * 0.4,
		lip = lip,
		fill = function()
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
			size = icon,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, pad, 0.5, 0),
		}),
		Label({
			Name = "Title",
			Text = function()
				local order = Store.order()
				if order == nil then
					return ""
				end
				if order.recore then
					return Wording.recoreTitle(order)
				elseif order.ready then
					return Text.fill(Strings.orders.layerDone, { layer = Store.deepestFloor() })
				elseif order.claimable then
					return Strings.orders.met
				end
				return Wording.orderTitle(order)
			end,
			size = textSize,
			shrink = width - left - bar - pad * 2,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, left, 0.5, 0),
			Size = UDim2.new(1, -left - bar - pad * 2, 0, textSize + 4),
			TextXAlignment = Enum.TextXAlignment.Left,
			New("UITextSizeConstraint")({ MaxTextSize = textSize }),
		}),
		ProgressBar({
			Name = "Progress",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -pad, 0.5, 0),
			Size = UDim2.fromOffset(bar, math.floor(face * 0.6)),
			textSize = if props.compact then 12 else 16,
			fill = Theme.fills.progress,
			Visible = function()
				return not waiting()
			end,
			New("UIScale")({ Motion.popWhen(progress, 1.1) }),
			progress = function()
				local order = Store.order()
				return if order then order.progress / math.max(order.goal, 1) else 0
			end,
			text = function()
				local order = Store.order()
				if order == nil then
					return ""
				end
				return Text.fill(Strings.hud.orderCard.progress, {
					count = NumberFormat.commas(math.min(order.progress, order.goal)),
					target = NumberFormat.commas(order.goal),
				})
			end,
		}),
		-- What pressing it does, once the quest or the layer is done.
		New("Frame")({
			Name = "Claim",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -pad, 0.5, 0),
			Size = UDim2.fromOffset(bar, math.floor(face * 0.7)),
			BackgroundColor3 = Theme.colors.white,
			Visible = waiting,
			Shape.corner(Theme.radius.round),
			Shape.fill(function()
				return if ready() or recore() then Theme.fills.pink else Theme.fills.green
			end),
			Shape.outline(Theme.stroke.thin),
			Label({
				Text = function()
					if recore() then
						return Strings.orders.recoreButton
					end
					return if ready() then Strings.orders.breakThrough else Strings.orders.claim
				end,
				size = textSize,
				shrink = bar - 10,
				Position = UDim2.fromOffset(4, 0),
				Size = UDim2.new(1, -8, 1, 0),
			}),
		}),
	}))
end
