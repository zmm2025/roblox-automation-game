--!strict
--# selene: allow(mixed_table)
-- The Recore: what the player gets for it, what they keep and what starts again, and a button that has to be pressed
-- twice. The server works out the Core Shards for itself; the number here is worked out the same way.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Button = require("../components/Button")
local Content = require(ReplicatedStorage.Shared.content.Content)
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local Net = require(ReplicatedStorage.Net)
local New = require("../New")
local Panel = require("../components/Panel")
local Recore = require(ReplicatedStorage.Shared.rules.Recore)
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

-- How long the button stays ready for its second press.
local ARMED_SECONDS = 4

local REGULAR =
	{ icon = 110, gain = 64, text = 24, small = 19, column = 300, columnHeight = 150, button = 84, gap = 14 }
local COMPACT = { icon = 58, gain = 36, text = 16, small = 13, column = 210, columnHeight = 92, button = 56, gap = 6 }

local function gain(): number
	return Recore.gain({ cash = 0, lifetime = Store.lifetime(), shards = Store.shards(), sparks = 0, carry = 0 })
end

-- What the Core Shards add to cash once this Recore is done, in percent.
local function bonusAfter(): number
	return (Store.shards() + gain()) * Content.tuning.shardBonusPermille // 10
end

-- What else it does, if anything.
local function extra(): string
	local state = Store.recore()
	if state.beacon > 0 then
		return Strings.recore.raisesBeacon
	elseif state.count < (Content.tuning.recore.needed[Content.tuning.recore.layer + 1] or 0) then
		return Strings.recore.opensLayers
	end
	return ""
end

return function(): any
	local layout = if Vide.untrack(Viewport.compact) then COMPACT else REGULAR
	local armedAt = Vide.source(nil :: number?)

	local function ready(): boolean
		return Store.recore().ready
	end

	local function column(title: string, text: string, fill: Theme.Fill, order: number): any
		return Panel({
			Name = title,
			LayoutOrder = order,
			fill = fill,
			padding = 10,
			Size = UDim2.fromOffset(layout.column, layout.columnHeight),
			New("UIListLayout")({
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, 4),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Label({ Text = title, size = layout.text, LayoutOrder = 1, Size = UDim2.new(1, 0, 0, layout.text + 4) }),
			Label({
				Text = text,
				size = layout.small,
				font = "body",
				TextWrapped = true,
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 1, -layout.text - 10),
			}),
		})
	end

	local function confirm()
		local at = armedAt()
		if at and os.clock() - at <= ARMED_SECONDS then
			armedAt(nil)
			Net.Recore.fire()
			Store.closeScreen()
			return
		end
		armedAt(os.clock())
		task.delay(ARMED_SECONDS, function()
			if armedAt() and os.clock() - (armedAt() :: number) >= ARMED_SECONDS then
				armedAt(nil)
			end
		end)
	end

	return New("Frame")({
		Name = "Recore",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		New("UIListLayout")({
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, layout.gap),
		}),

		Icon({
			name = "recore",
			size = layout.icon,
			LayoutOrder = 1,
			New("UIScale")({ Motion.breathe(ready, 1.08) }),
		}),

		-- Not yet.
		Label({
			Name = "Locked",
			Visible = function()
				return not ready()
			end,
			Text = Strings.recore.locked,
			size = layout.text * 1.2,
			LayoutOrder = 2,
			Size = UDim2.new(0.9, 0, 0, layout.text * 1.2 + 6),
		}),

		-- What it pays.
		Label({
			Name = "GainTitle",
			Visible = ready,
			Text = Strings.recore.gainTitle,
			size = layout.text,
			color = Theme.colors.gold,
			LayoutOrder = 3,
			Size = UDim2.new(0.9, 0, 0, layout.text + 2),
		}),
		Label({
			Name = "Gain",
			Visible = ready,
			Text = function()
				return Text.fill(Strings.recore.gain, { count = gain() })
			end,
			size = layout.gain,
			gradient = Theme.fills.gold,
			LayoutOrder = 4,
			Size = UDim2.new(0.9, 0, 0, layout.gain + 6),
		}),
		Label({
			Name = "Bonus",
			Text = function()
				return Text.fill(
					Strings.recore.have,
					{ count = Store.shards() + if ready() then gain() else 0, percent = bonusAfter() }
				)
			end,
			size = layout.small,
			font = "bodyHeavy",
			color = Theme.colors.mint,
			LayoutOrder = 5,
			Size = UDim2.new(0.9, 0, 0, layout.small + 4),
		}),

		-- What it keeps, and what starts again.
		New("Frame")({
			Name = "Columns",
			Visible = ready,
			BackgroundTransparency = 1,
			LayoutOrder = 6,
			Size = UDim2.fromOffset(layout.column * 2 + layout.gap, layout.columnHeight),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, layout.gap),
			}),
			column(Strings.recore.keepsTitle, Strings.recore.keeps, Theme.fills.panelDeep, 1),
			column(Strings.recore.resetsTitle, Strings.recore.resets, Theme.fills.panelDeep, 2),
		}),
		Label({
			Name = "Extra",
			Visible = function()
				return ready() and extra() ~= ""
			end,
			Text = extra,
			size = layout.text,
			color = Theme.colors.gold,
			LayoutOrder = 7,
			Size = UDim2.new(0.9, 0, 0, layout.text + 4),
		}),

		New("Frame")({
			Name = "Buttons",
			Visible = ready,
			BackgroundTransparency = 1,
			LayoutOrder = 8,
			Size = UDim2.fromOffset(layout.column * 2 + layout.gap, layout.button),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, layout.gap),
			}),
			Button({
				Name = "Cancel",
				label = Strings.recore.cancel,
				kind = "secondary",
				textSize = layout.text,
				LayoutOrder = 1,
				Size = UDim2.fromOffset(layout.column * 0.8, layout.button),
				onActivated = Store.closeScreen,
			}),
			Button({
				Name = "Confirm",
				label = function()
					return if armedAt() then Strings.recore.confirmAgain else Strings.recore.confirm
				end,
				kind = "danger",
				icon = "recore",
				textSize = layout.text,
				breathe = function()
					return armedAt() ~= nil
				end,
				LayoutOrder = 2,
				Size = UDim2.fromOffset(layout.column * 1.1, layout.button),
				onActivated = confirm,
			}),
		}),
	})
end
