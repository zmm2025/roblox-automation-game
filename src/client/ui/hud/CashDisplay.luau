--!strict
--# selene: allow(mixed_table)
-- Top left, under Roblox's buttons: the player's cash, and what they earn each second. The bag has its own readout beside
-- it: see BagMeter. HudLayout says how big each part is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Anchors = require("../Anchors")
local Counter = require("../components/Counter")
local HudLayout = require("../HudLayout")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Measure = require("../Measure")
local Motion = require("../Motion")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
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
	local look = HudLayout.of(compact).cash
	local coin = look.coin
	local size = look.text
	local textLeft = coin + (if compact then 6 else 10)

	local numberArea: Frame = New("Frame")({
		Name = "PopupAnchor",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(textLeft, 0),
		-- As wide as the number, so popups start where it ends.
		Size = function()
			return UDim2.fromOffset(Measure.text(NumberFormat.cash(Store.cash(), true), size), coin)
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
		Size = UDim2.fromOffset(look.width, coin + look.rateHeight),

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
			Size = UDim2.fromOffset(look.width - textLeft, coin),
		}),
		numberArea,
		Label({
			Name = "Rate",
			Text = function()
				return Text.fill(Strings.hud.cashPerSecond, { cash = NumberFormat.cashRate(Store.cashPerSecond()) })
			end,
			size = look.rate,
			color = Theme.colors.mint,
			Position = UDim2.fromOffset(textLeft, coin - 2),
			Size = UDim2.fromOffset(120, look.rateHeight),
			TextXAlignment = Enum.TextXAlignment.Left,
			-- A bump each time the factory gets faster.
			New("UIScale")({
				Motion.popWhen(function()
					best = math.max(best, Store.cashPerSecond())
					return best
				end, 1.25),
			}),
		}),
	}))
end
