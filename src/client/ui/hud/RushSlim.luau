--!strict
--# selene: allow(mixed_table)
-- The Rush Quest in one slim line while building, under the Core Quest's slim line and as wide: what it asks for, how
-- far along it is, and the time left draining along its foot. It goes slim and comes back with the Core Quest card, so
-- the two always match. When it ends it shows how, as the card does. Pressing it does what pressing the card does.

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
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)

export type Props = {
	compact: boolean,
	onActivated: () -> (),
	[any]: any,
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
	local look = HudLayout.of(props.compact).order
	local width, height = look.width, look.slim
	local lip = if props.compact then 3 else 4
	local face = height - lip
	local icon = math.floor(face * 0.8)
	local pad = math.floor(face * 0.14)
	local bar = math.floor(width * 0.34)
	local textSize = if props.compact then 13 else 18
	local left = pad + icon + pad

	-- The last one, which stays while the line goes.
	local shown = Vide.source(nil :: Store.Rush?)
	Vide.effect(function()
		local rush = Store.rush()
		if rush then
			shown(rush)
		end
	end)
	local function won(): boolean
		local rush = shown()
		return rush ~= nil and rush.won == true
	end
	local function missed(): boolean
		local rush = shown()
		return rush ~= nil and rush.missed == true
	end

	return Pressable(Props.forward(props, {
		Name = "RushSlim",
		Size = UDim2.fromOffset(width, height),
		onActivated = props.onActivated,
		radius = face * 0.4,
		lip = lip,
		fill = function()
			return if won() then Theme.fills.green elseif missed() then Theme.fills.disabled else Theme.fills.orange
		end,
		modifier = New("UIScale")({ Motion.popWhen(won, 1.08) }),
		tooltip = function(): string?
			return if won() or missed() then nil else Strings.hud.orderCard.hint
		end,

		Icon({
			name = function()
				local rush = shown()
				return if rush == nil or rush.missed then "clock" elseif rush.won then "trophy" else rush.item
			end,
			size = icon,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, pad, 0.5, 0),
		}),
		Label({
			Name = "Title",
			Text = function()
				local rush = shown()
				if rush == nil then
					return ""
				elseif rush.won then
					return Strings.orders.rush.won
				elseif rush.missed then
					return Strings.orders.rush.missed
				end
				return Text.fill(
					Strings.orders.rush.start,
					{ count = rush.count, item = nameOf(rush.item), time = NumberFormat.time(rush.secondsLeft) }
				)
			end,
			size = textSize,
			shrink = width - left - bar - pad * 2,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, left, 0.5, 0),
			Size = function()
				local room = if won() or missed() then pad else bar + pad * 2
				return UDim2.new(1, -left - room, 0, textSize + 4)
			end,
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
				return not (won() or missed())
			end,
			progress = function()
				local rush = shown()
				return if rush then rush.sold / math.max(rush.count, 1) else 0
			end,
			text = function()
				local rush = shown()
				if rush == nil then
					return ""
				end
				return Text.fill(Strings.orders.rush.progress, {
					count = NumberFormat.commas(math.min(rush.sold, rush.count)),
					target = NumberFormat.commas(rush.count),
				})
			end,
		}),
		-- The time left, draining along its foot.
		New("Frame")({
			Name = "Timer",
			BackgroundColor3 = Theme.colors.track,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, face * 0.4, 1, -2),
			Size = UDim2.new(1, -face * 0.8, 0, if props.compact then 3 else 4),
			Visible = function()
				return not (won() or missed())
			end,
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
	}))
end
