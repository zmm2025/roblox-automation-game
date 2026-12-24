--!strict
--# selene: allow(mixed_table)
-- The bag, beside the cash: how much hand-mined ore the player is carrying, against how much the bag holds. It is always
-- there, ore flies into it as it is mined (see CoinBurst), and it turns red and throbs when it is full, so that a full
-- bag is hard to miss without anything coming up in the middle of the screen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Anchors = require("../Anchors")
local Icon = require("../components/Icon")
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

export type Props = {
	width: number,
	height: number,
	[any]: any,
}

local function isFull(): boolean
	local backpack = Store.backpack()
	return backpack.count >= backpack.capacity
end

return function(props: Props): any
	local width, height = props.width, props.height
	local icon = math.floor(height * 0.86)
	local pad = math.max(math.floor(height * 0.12), 3)
	local barLeft = pad + icon + pad
	return New("Frame")(Props.forward(props, {
		Name = "Bag",
		Size = UDim2.fromOffset(width, height),
		BackgroundColor3 = Theme.colors.white,
		Active = true,
		Tooltip.attach(Strings.hud.bag.tip),
		Shape.corner(Theme.radius.round),
		Shape.fill(function()
			return if isFull() then Theme.fills.red else Theme.fills.panel
		end),
		Shape.outline(Theme.stroke.medium),
		New("UIScale")({
			Motion.breathe(isFull, 1.07),
		}),

		Icon({
			name = "backpack",
			size = icon,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, pad, 0.5, 0),
			Anchors.set("bag"),
			New("UIScale")({ Motion.popWhen(Store.bagLanded, 1.3) }),
		}),
		ProgressBar({
			Name = "Fill",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, barLeft, 0.5, 0),
			Size = UDim2.fromOffset(width - barLeft - pad - 2, math.max(math.floor(height * 0.62), 16)),
			fill = function()
				return if isFull() then Theme.fills.gold else Theme.fills.orange
			end,
			-- Never under 13, so the count still reads on a phone.
			textSize = math.max(math.floor(height * 0.44), 13),
			progress = function()
				local backpack = Store.backpack()
				return math.clamp(backpack.count / math.max(backpack.capacity, 1), 0, 1)
			end,
			text = function()
				local backpack = Store.backpack()
				local template = if isFull() then Strings.hud.bag.full else Strings.hud.bag.count
				return Text.fill(template, {
					count = NumberFormat.commas(backpack.count),
					target = NumberFormat.commas(backpack.capacity),
				})
			end,
		}),
	}))
end
