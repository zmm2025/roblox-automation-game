--!strict
--# selene: allow(mixed_table)
-- Top left: the player's cash, what they earn each second, and how full their backpack is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Anchors = require("../Anchors")
local Chip = require("../components/Chip")
local Counter = require("../components/Counter")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local ProgressBar = require("../components/ProgressBar")
local Props = require("../Props")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)

export type Props = {
	compact: boolean,
	[any]: any,
}

local POPUP_SECONDS = 0.9

-- "+$1.2K" rising past the cash when it jumps.
local function popup(amount: number, size: number): any
	local label = Label({
		Name = "Popup",
		Text = Text.fill(Strings.hud.salePopup, { cash = NumberFormat.cash(amount) }),
		size = size,
		color = Theme.colors.mint,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(1, 10, 0.5, 6),
		Size = UDim2.fromOffset(200, size),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local info = TweenInfo.new(POPUP_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	Motion.tween(label, info, { Position = UDim2.new(1, 10, 0.5, -16) })
	local fade = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, POPUP_SECONDS - 0.3)
	Motion.tween(label, fade, { TextTransparency = 1 })
	Motion.tween(label:FindFirstChildOfClass("UIStroke") :: Instance, fade, { Transparency = 1 })
	task.delay(POPUP_SECONDS, label.Destroy, label)
	return label
end

return function(props: Props): any
	local compact = props.compact
	local coin = if compact then 38 else 62
	local size = if compact then 34 else Theme.text.cash
	local textLeft = coin + (if compact then 8 else 12)

	local function full(): boolean
		local backpack = Store.backpack()
		return backpack.count >= backpack.capacity
	end

	local numberArea: Frame = New("Frame")({
		Name = "PopupAnchor",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(textLeft, 0),
		-- As wide as the number, so popups start where it ends.
		Size = function()
			return UDim2.fromOffset(size * 0.5 * #NumberFormat.cash(Store.cash(), true), coin)
		end,
	})
	local best = 0
	local last = Store.cash()
	Vide.effect(function()
		local cash = Store.cash()
		local gained = cash - last
		if gained > math.max(last * 0.08, 1) and last > 0 then
			popup(gained, size * 0.55).Parent = numberArea
		end
		last = cash
	end)

	return New("Frame")(Props.forward(props, {
		Name = "Cash",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(if compact then 220 else 340, if compact then 62 else 140),

		Icon({
			name = "coin",
			size = coin,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(coin / 2, coin / 2),
			Anchors.set("cash"),
			New("UIScale")({ Motion.popWhen(Store.coinsLanded, 1.22) }),
		}),
		Counter({
			value = Store.cash,
			format = function(value)
				return NumberFormat.cash(value, true)
			end,
			size = size,
			Position = UDim2.fromOffset(textLeft, 0),
			Size = UDim2.fromOffset(260, coin),
		}),
		numberArea,
		Label({
			Name = "Rate",
			Text = function()
				return Text.fill(Strings.hud.cashPerSecond, { cash = NumberFormat.cashRate(Store.cashPerSecond()) })
			end,
			size = if compact then 18 else 28,
			color = Theme.colors.mint,
			Position = UDim2.fromOffset(textLeft, coin + (if compact then -3 else -2)),
			Size = UDim2.fromOffset(120, if compact then 24 else 34),
			TextXAlignment = Enum.TextXAlignment.Left,
			-- A bump each time the factory gets faster.
			New("UIScale")({
				Motion.popWhen(function()
					best = math.max(best, Store.cashPerSecond())
					return best
				end, 1.25),
			}),
		}),

		Chip({
			Name = "Backpack",
			height = if compact then 25 else 36,
			fill = function()
				return if full() then Theme.fills.red else Theme.fills.panel
			end,
			Position = if compact then UDim2.fromOffset(134, coin - 3) else UDim2.fromOffset(2, coin + 38),
			Visible = function()
				return Store.backpack().count > 0
			end,
			Icon({ name = "backpack", size = if compact then 20 else 30, LayoutOrder = 1 }),
			ProgressBar({
				Name = "Fill",
				Size = UDim2.fromOffset(if compact then 58 else 96, if compact then 16 else 22),
				LayoutOrder = 2,
				fill = Theme.fills.orange,
				textSize = if compact then 12 else 17,
				progress = function()
					local backpack = Store.backpack()
					return backpack.count / math.max(backpack.capacity, 1)
				end,
				text = function()
					local backpack = Store.backpack()
					return Text.fill(
						Strings.hud.orderCard.progress,
						{ count = backpack.count, target = backpack.capacity }
					)
				end,
			}),
		}),
	}))
end
