--!strict
--# selene: allow(mixed_table)
-- The Recore: what the player gets for it, what they keep and what starts again, and a button that has to be pressed
-- twice. The server works out the Core Shards for itself; the number here is worked out the same way.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Button = require("../components/Button")
local Cues = require("../../play/Cues")
local Icon = require("../components/Icon")
local Content = require(ReplicatedStorage.Shared.content.Content)
local Label = require("../components/Label")
local Net = require(ReplicatedStorage.Net)
local New = require("../New")
local Panel = require("../components/Panel")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Recore = require(ReplicatedStorage.Shared.rules.Recore)
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

-- How long the button stays ready for its second press.
local ARMED_SECONDS = 4

-- Sized to fit the window's body: 456 design pixels high, or 230 on a phone.
local REGULAR = { gain = 56, text = 24, small = 19, column = 320, columnHeight = 128, button = 76, gap = 12, pad = 10 }
local COMPACT = { gain = 30, text = 15, small = 12, column = 236, columnHeight = 62, button = 44, gap = 5, pad = 6 }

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
			padding = layout.pad,
			Size = UDim2.fromOffset(layout.column, layout.columnHeight),
			New("UIListLayout")({
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, 2),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Label({ Text = title, size = layout.text, LayoutOrder = 1, Size = UDim2.new(1, 0, 0, layout.text + 4) }),
			Label({
				Text = text,
				size = layout.small,
				font = "body",
				TextWrapped = true,
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 1, -layout.text - 6),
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
		Cues.play("RecoreCharge")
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
				return Text.fill(Strings.recore.gain, { count = NumberFormat.commas(gain()) })
			end,
			size = layout.gain,
			gradient = Theme.fills.gold,
			LayoutOrder = 4,
			Size = UDim2.new(0.9, 0, 0, layout.gain + 6),
		}),
		-- The total after this Recore. Not while it is locked: the percent counts what a Recore would pay, which a player
		-- who can't Recore yet doesn't have (it read "0 Core Shards total · +45% cash forever").
		Label({
			Name = "Bonus",
			Visible = ready,
			Text = function()
				return Text.fill(Strings.recore.have, {
					count = NumberFormat.commas(Store.shards() + gain()),
					percent = NumberFormat.commas(bonusAfter()),
				})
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
		-- With the Star Beacon beside it, when that is what grows.
		New("Frame")({
			Name = "Extra",
			Visible = function()
				return ready() and extra() ~= ""
			end,
			BackgroundTransparency = 1,
			LayoutOrder = 7,
			Size = UDim2.new(0.9, 0, 0, layout.text + 8),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, layout.gap),
			}),
			Icon({
				name = "star_beacon",
				size = layout.text + 8,
				Visible = function()
					return Store.recore().beacon > 0
				end,
				LayoutOrder = 1,
			}),
			Label({
				Text = extra,
				size = layout.text,
				color = Theme.colors.gold,
				LayoutOrder = 2,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, layout.text + 4),
			}),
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
