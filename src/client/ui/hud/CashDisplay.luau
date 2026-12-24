--!strict
--# selene: allow(mixed_table)
-- Top left, under Roblox's buttons: the player's cash, what they earn each second, and their Friend Boost while they have
-- one. The bag has its own readout beside
-- it: see BagMeter. HudLayout says how big each part is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Anchors = require("../Anchors")
local Counter = require("../components/Counter")
local FriendChip = require("./FriendChip")
local HudLayout = require("../HudLayout")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Measure = require("../Measure")
local Motion = require("../Motion")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Props = require("../Props")
local Shape = require("../components/Shape")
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
-- Cash from an event stays longer, in the event chip's pink with the event's icon, so it reads apart from the factory's.
local EVENT_POPUP_SECONDS = 2.2
-- A jump in the cash this soon after event cash is that cash, already shown.
local EVENT_COVERS_SECONDS = 1.5
local EVENT_ICONS: { [string]: string } = {
	meteorShower = "meteor",
	miniMeteor = "meteor",
	goldRush = "coin",
	overdrive = "bolt",
	giantGeode = "geode",
}

-- "+$1.2K" rising past the cash when it jumps.
local function popup(amount: number, size: number): any
	local label = Label({
		Name = "Popup",
		Text = Text.fill(Strings.hud.salePopup, { cash = NumberFormat.cash(amount) }),
		size = size,
		color = Theme.colors.mint,
		AnchorPoint = Vector2.new(0, 0.5),
		-- offset: where it starts rising from, below the cash; it tweens up past it.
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

-- "+$12.4K" with the event's icon, in a pink pill rising past the cash.
local function eventPopup(event: string, amount: number, size: number): any
	local pill = New("Frame")({
		Name = "EventPopup",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(1, 10, 0.5, 10),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, size * 1.5),
		BackgroundColor3 = Theme.colors.white,
		Shape.corner(size),
		Shape.fill(Theme.fills.pink),
		Shape.outline(Theme.stroke.thin),
		New("UIPadding")({ PaddingLeft = UDim.new(0, size * 0.2), PaddingRight = UDim.new(0, size * 0.45) }),
		New("UIListLayout")({
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, size * 0.2),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		New("UIScale")({ Scale = 1 }),
		Icon({ name = EVENT_ICONS[event] or "star", size = size * 1.25, LayoutOrder = 1 }),
		Label({
			Text = Text.fill(Strings.hud.salePopup, { cash = NumberFormat.cash(amount) }),
			size = size,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
		}),
	})
	local scale = pill:FindFirstChildOfClass("UIScale") :: UIScale
	scale.Scale = 0.4
	Motion.tween(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
	local rise = TweenInfo.new(EVENT_POPUP_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	Motion.tween(pill, rise, { Position = UDim2.new(1, 10, 0.5, -14) })
	task.delay(EVENT_POPUP_SECONDS - 0.35, function()
		if scale.Parent then
			Motion.tween(scale, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 })
		end
	end)
	task.delay(EVENT_POPUP_SECONDS, pill.Destroy, pill)
	return pill
end

return function(props: Props): any
	local compact = props.compact
	local look = HudLayout.of(compact).cash
	local coin = look.coin
	local size = look.text
	local textLeft = coin + (if compact then 6 else 10)

	-- On a phone the Friend Boost chip is at the end of the number's row, so popups start past it.
	local function popupsFrom(): number
		local number = Measure.text(NumberFormat.cash(Store.cash(), true), size)
		return if compact and Store.friendBoost() > 0 then math.max(number, look.width - textLeft - 6) else number
	end

	local numberArea: Frame = New("Frame")({
		Name = "PopupAnchor",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(textLeft, 0),
		-- As wide as the number, so popups start where it ends.
		Size = function()
			return UDim2.fromOffset(popupsFrom(), coin)
		end,
	})
	local function rateText(): string
		return Text.fill(Strings.hud.cashPerSecond, { cash = NumberFormat.cashRate(Store.cashPerSecond()) })
	end
	-- The widest the rate has been, so that the Friend Boost chip after it doesn't move as the digits change.
	local widest = Vide.source(0)
	Vide.effect(function()
		local wide = Measure.fixed(rateText(), look.rate)
		if wide > Vide.untrack(widest) then
			widest(wide)
		end
	end)

	local best = 0
	local last = Store.cash()
	local eventAt = -math.huge
	local lastEvent = Vide.untrack(Store.eventCash)
	Vide.effect(function()
		local earned = Store.eventCash()
		if earned == nil or earned == lastEvent then
			return
		end
		lastEvent = earned
		eventAt = os.clock()
		eventPopup(earned.event, earned.cash, size * 0.5).Parent = numberArea
	end)
	Vide.effect(function()
		local cash = Store.cash()
		local gained = cash - last
		local covered = os.clock() - eventAt < EVENT_COVERS_SECONDS
		if gained > math.max(last * 0.08, 1) and last > 0 and not covered then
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
			Text = rateText,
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
				end, HudLayout.RATE_POP),
			}),
		}),
		FriendChip({
			height = look.boost.height,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = function()
				return UDim2.fromOffset(HudLayout.boostLeft(compact, textLeft, widest()), look.boost.middle)
			end,
		}),
	}))
end
