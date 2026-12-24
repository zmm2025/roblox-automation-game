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
local Measure = require("../Measure")
local Net = require(ReplicatedStorage.Net)
local New = require("../New")
local Panel = require("../components/Panel")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Recore = require(ReplicatedStorage.Shared.rules.Recore)
local RecoreTiles = require("../RecoreTiles")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")
local Wording = require("../Wording")

-- How long the button stays ready for its second press.
local ARMED_SECONDS = 4

-- Sized to fit the window's body: 456 design pixels high, or 282 on a phone. The two boxes share `room`, by how much
-- each holds. `small` and `tileText` are 11 pixels or more on the smallest phone.
local REGULAR = {
	gain = 56,
	text = 24,
	small = 19,
	room = 736,
	columnHeight = 138,
	columnGap = 6,
	picture = 44,
	tileText = 16,
	cancel = 256,
	confirm = 352,
	button = 76,
	between = 12,
	gap = 12,
	pad = 10,
}
local COMPACT = {
	gain = 30,
	text = 15,
	small = 13,
	room = 570,
	columnHeight = 92,
	columnGap = 2,
	picture = 34,
	tileText = 13,
	cancel = 189,
	confirm = 260,
	button = 44,
	between = 10,
	gap = 8,
	pad = 5,
}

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

-- A picture with a green arrow up over its top right, in the places Core Boost's art has its coin and its arrow. The
-- arrow is narrower than its square, so it stands centred in a box as wide as it is drawn.
local function boosted(name: string, size: number, order: number): any
	return New("Frame")({
		Name = "Icon",
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Size = UDim2.fromOffset(size, size),
		Icon({
			name = name,
			size = size * 0.9,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
		}),
		New("Frame")({
			Name = "Arrow",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1.05, -0.02),
			Size = UDim2.fromScale(0.55, 0.74),
			ZIndex = 2,
			Icon({
				name = "boost_arrow",
				size = size * 0.78,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			}),
		}),
	})
end

-- How wide each tile is: as its label needs, or as its picture does. The art is drawn a little past its box.
local function widthsOf(entries: { RecoreTiles.Tile }, picture: number, size: number): { number }
	local widths = {}
	for _, entry in entries do
		local wide = picture * 1.12
		for _, line in string.split((Strings.recore.tiles :: any)[entry.id], "\n") do
			wide = math.max(wide, Measure.text(line, size, "body"))
		end
		-- And a little over: at some scales text comes out a few percent wider than it measures.
		table.insert(widths, math.ceil(wide * 1.05) + 2)
	end
	return widths
end

return function(): any
	local layout = if Vide.untrack(Viewport.compact) then COMPACT else REGULAR
	local kept = widthsOf(RecoreTiles.keeps, layout.picture, layout.tileText)
	local reset = widthsOf(RecoreTiles.resets, layout.picture, layout.tileText)
	local tileGap, keptWidth, resetWidth = RecoreTiles.share(kept, reset, layout.room, layout.pad)
	local armedAt = Vide.source(nil :: number?)

	local function ready(): boolean
		return Store.recore().ready
	end

	-- A picture with a word or two under it. Two lines of room, so that the pictures of a row are level.
	local function tile(entry: RecoreTiles.Tile, width: number, order: number): any
		return New("Frame")({
			Name = entry.id,
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Size = UDim2.fromOffset(width, layout.picture + 2 + layout.tileText * 2),
			New("UIListLayout")({
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, 2),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			if entry.boosted
				then boosted(entry.icon, layout.picture, 1)
				else Icon({
					name = entry.icon,
					size = layout.picture,
					color = if entry.tint then (Theme.fills :: any)[entry.tint].bottom else nil,
					LayoutOrder = 1,
				}),
			Label({
				Text = (Strings.recore.tiles :: any)[entry.id],
				size = layout.tileText,
				font = "body",
				TextYAlignment = Enum.TextYAlignment.Top,
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, layout.tileText * 2),
			}),
		})
	end

	local function column(
		title: string,
		icon: string,
		color: Color3?,
		entries: { RecoreTiles.Tile },
		widths: { number },
		width: number,
		fill: Theme.Fill,
		order: number
	): any
		local tiles = {}
		for index, entry in entries do
			table.insert(tiles, tile(entry, widths[index], index))
		end
		return Panel({
			Name = title,
			LayoutOrder = order,
			fill = fill,
			padding = layout.pad,
			Size = UDim2.fromOffset(width, layout.columnHeight),
			New("UIListLayout")({
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, layout.columnGap),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			New("Frame")({
				Name = "Title",
				BackgroundTransparency = 1,
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, layout.text + 2),
				New("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, layout.pad * 0.8),
				}),
				Icon({ name = icon, color = color, size = layout.text + 2, LayoutOrder = 1 }),
				Label({
					Text = title,
					size = layout.text,
					LayoutOrder = 2,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromOffset(0, layout.text + 2),
				}),
			}),
			New("Frame")({
				Name = "Tiles",
				BackgroundTransparency = 1,
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, layout.picture + 2 + layout.tileText * 2),
				New("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, tileGap),
				}),
				tiles,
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
				return Wording.shards(gain())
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
			Size = UDim2.fromOffset(keptWidth + layout.between + resetWidth, layout.columnHeight),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, layout.between),
			}),
			column(
				Strings.recore.keepsTitle,
				"check",
				Theme.fills.green.bottom,
				RecoreTiles.keeps,
				kept,
				keptWidth,
				Theme.fills.panelDeep,
				1
			),
			column(
				Strings.recore.resetsTitle,
				"recore",
				nil,
				RecoreTiles.resets,
				reset,
				resetWidth,
				Theme.fills.panelDeep,
				2
			),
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
			Size = UDim2.fromOffset(layout.cancel + layout.gap + layout.confirm, layout.button),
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
				Size = UDim2.fromOffset(layout.cancel, layout.button),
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
				Size = UDim2.fromOffset(layout.confirm, layout.button),
				onActivated = confirm,
			}),
		}),
	})
end
