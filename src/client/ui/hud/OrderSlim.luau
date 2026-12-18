--!strict
--# selene: allow(mixed_table)
-- The Core Quest in one slim line, where the card is while building: what to sell, and how far along it is. Build mode
-- needs the room the whole card takes, but the quest is what the building is for, so it stays in sight. Pressing it
-- does what pressing the card does.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudLayout = require("../HudLayout")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Pressable = require("../components/Pressable")
local ProgressBar = require("../components/ProgressBar")
local Props = require("../Props")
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
	local function progress(): number
		local order = Store.order()
		return if order then order.progress else 0
	end

	return Pressable(Props.forward(props, {
		Name = "OrderSlim",
		Size = UDim2.fromOffset(width, height),
		onActivated = props.onActivated,
		radius = face * 0.4,
		lip = lip,
		fill = function()
			return if ready() then Theme.fills.gold else Theme.fills.panel
		end,
		breathe = ready,
		tooltip = Strings.hud.orderCard.hint,

		Icon({
			name = function()
				local order = Store.order()
				if order == nil then
					return "gem"
				end
				return if order.ready then "core" else order.itemId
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
				return if order.ready then Strings.orders.breakthroughReady else Wording.orderTitle(order)
			end,
			size = textSize,
			fit = true,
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
				return Text.fill(
					Strings.hud.orderCard.progress,
					{ count = math.min(order.progress, order.goal), target = order.goal }
				)
			end,
		}),
	}))
end
