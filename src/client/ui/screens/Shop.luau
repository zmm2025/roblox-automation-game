--!strict
--# selene: allow(mixed_table)
-- What the shop sells: every upgrade in the content, at its next level.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Anchors = require("../Anchors")
local Content = require(ReplicatedStorage.Shared.content.Content)
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local Net = require(ReplicatedStorage.Net)
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Pressable = require("../components/Pressable")
local Progress = require(ReplicatedStorage.Shared.rules.Progress)
local ScrollBox = require("../components/ScrollBox")
local Shape = require("../components/Shape")
local SparkShop = require("../SparkShop")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")
local Wording = require("../Wording")

local REGULAR = {
	row = 104,
	gap = 12,
	icon = 78,
	name = 28,
	effect = 19,
	pip = 9,
	button = 196,
	max = 124,
	-- Between the two buttons, whose outlines are drawn outside them.
	between = 16,
	price = 28,
	lock = 18,
	pad = 18,
	funds = 34,
}
local COMPACT = {
	row = 62,
	gap = 6,
	icon = 46,
	name = 18,
	effect = 13,
	pip = 6,
	button = 132,
	max = 86,
	between = 14,
	price = 19,
	lock = 13,
	pad = 10,
	funds = 22,
}

-- A row that can't be bought from yet.
local LOCKED: Theme.Fill =
	{ top = Color3.fromHex("#3d3263"), bottom = Color3.fromHex("#271f45"), lip = Color3.fromHex("#150A2B") }

-- The most room for the marks that show the level. With more levels than this, there's a bar instead.
local PIPS_WIDTH = 220
local MOST_PIPS = 16

-- Room for a row's outline, with a pixel to spare.
local OUTLINE = Theme.stroke.medium + 2

-- The order they're in, roughly as quests put them on sale. Any others come after.
local FIRST = { "pickaxe_power", "bigger_bag", "core_boost", "belt_speed", "offline_vault" }

-- Every upgrade there is, always in the same order.
local function ids(): { string }
	local list = {}
	for id in Upgrades.new() do
		table.insert(list, id)
	end
	local function rank(id: string): number
		return table.find(FIRST, id) or #FIRST + 1
	end
	table.sort(list, function(a: string, b: string)
		if rank(a) ~= rank(b) then
			return rank(a) < rank(b)
		end
		return a < b
	end)
	return list
end

-- What rules/Upgrades asks of a player's progress.
local function progress(): Progress.State
	return { tracks = Store.tracks() } :: any
end

-- What to do to put a level of an upgrade on sale, or be given it.
local function lockedBy(id: string, level: number): string
	for layer, quests in Content.quests do
		for number, quest in quests do
			for _, unlock in quest.unlocks :: { any } do
				local isIt = unlock.id == id and (unlock.kind == "track" or unlock.kind == "upgrade")
				if isIt and (unlock.level == nil or unlock.level >= level) then
					return if layer <= Store.deepestFloor()
						then Text.fill(Strings.shop.lockedQuest, { quest = number })
						else Text.fill(Strings.shop.lockedLayer, { layer = layer })
				end
			end
		end
	end
	return Strings.travel.lockedFloor
end

local function Row(id: string, order: number, layout: typeof(REGULAR)): any
	local name, icon = Wording.upgrade(id)
	local levels = #Content.upgrades[id]
	local textLeft = layout.icon + 32

	local function level(): number
		return Store.upgrades()[id] or 1
	end
	local function price(): Upgrades.Price?
		return Upgrades.price(Store.upgrades(), id)
	end
	local function maxed(): boolean
		return Upgrades.next(Store.upgrades(), id) == nil
	end
	local function onSale(): boolean
		return Upgrades.isOnSale(Store.upgrades(), id, progress())
	end
	local function locked(): boolean
		return not maxed() and not onSale()
	end
	local function affordable(): boolean
		local funds = { cash = Store.cash(), sparks = Store.sparks() }
		return Upgrades.canBuy(Store.upgrades(), id, funds, progress())
	end

	-- Lights up when a level is bought.
	local flash: Frame = New("Frame")({
		Name = "Flash",
		BackgroundColor3 = Theme.colors.gold,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 5,
		Shape.corner(layout.row * 0.22),
	})
	local last = Vide.untrack(level)
	Vide.effect(function()
		local now = level()
		if now > last then
			flash.BackgroundTransparency = 0.1
			Motion.tween(flash, Theme.motion.flash, { BackgroundTransparency = 1 })
		end
		last = now
	end)

	local pipsWidth = PIPS_WIDTH * (layout.row / REGULAR.row)
	local pipWidth = math.min(layout.pip * 2.6, pipsWidth / levels - 3)
	local pips: { any } = {}
	if levels > MOST_PIPS then
		table.insert(
			pips,
			New("Frame")({
				Name = "Bar",
				Size = UDim2.fromOffset(pipsWidth, layout.pip),
				BackgroundColor3 = Theme.colors.track,
				Shape.corner(Theme.radius.round),
				New("Frame")({
					Name = "Fill",
					BackgroundColor3 = Theme.colors.gold,
					Size = function()
						return UDim2.fromScale(level() / levels, 1)
					end,
					-- At least as long as a pip, so the first levels of a long track show as more than a sliver.
					Visible = function()
						return level() > 0
					end,
					New("UISizeConstraint")({ MinSize = Vector2.new(layout.pip * 2.6, 0) }),
					Shape.corner(Theme.radius.round),
				}),
			})
		)
	end
	for index = 1, if levels > MOST_PIPS then 0 else levels do
		table.insert(
			pips,
			New("Frame")({
				Name = "Pip",
				LayoutOrder = index,
				Size = UDim2.fromOffset(pipWidth, layout.pip),
				BackgroundColor3 = function()
					return if level() >= index then Theme.colors.gold else Theme.colors.track
				end,
				Shape.corner(Theme.radius.round),
				New("UIScale")({
					Motion.popWhen(function()
						return level() >= index
					end, 1.8),
				}),
			})
		)
	end

	local function left(y: number, height: number, more: { [any]: any }): any
		more.Position = UDim2.new(0, textLeft, 0.5, y)
		-- On a phone the words come a little nearer the buttons, for the room.
		local apart = 12 + layout.between + (if layout == COMPACT then 8 else 16)
		more.Size = UDim2.new(1, -textLeft - layout.button - layout.max - apart, 0, height)
		more.TextXAlignment = Enum.TextXAlignment.Left
		return Label(more :: any)
	end

	-- What one press of Max would buy: how many levels, for how much.
	local function maxPreview(): (number, number, string?)
		local funds = { cash = Store.cash(), sparks = Store.sparks() }
		return Upgrades.maxBuy(Store.upgrades(), id, funds, progress(), Upgrades.MOST_AT_ONCE)
	end
	-- Max only shows when it buys more than the one Buy does, so there is one plain way to buy a level.
	local function many(): boolean
		return (maxPreview()) >= 2
	end

	return New("Frame")({
		Name = id,
		-- Always in the same place, whether it's on sale, locked or finished with, so that a row never moves under the
		-- player's finger.
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, layout.row),
		BackgroundColor3 = Theme.colors.white,
		Shape.corner(layout.row * 0.22),
		Shape.fill(function()
			return if locked() then LOCKED else Theme.fills.panelDeep
		end),
		New("UIStroke")({
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = function()
				return if affordable() then Theme.colors.gold else Theme.colors.ink
			end,
			Thickness = Theme.stroke.medium,
		}),

		New("Frame")({
			Name = "Picture",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, 14 + layout.icon / 2, 0.5, 0),
			Size = UDim2.fromOffset(layout.icon, layout.icon),
			New("UIScale")({ Motion.popWhen(level, 1.45) }),
			Icon({ name = icon, size = layout.icon }),
		}),
		left(-layout.row * 0.4, layout.name + 4, { Text = name, size = layout.name }),
		left(-layout.row * 0.4 + layout.name + 6, layout.effect + 4, {
			Text = function()
				local now = Wording.upgradeLevel(id, level())
				if maxed() then
					return now
				end
				-- What the next level changes, beside what there is now, so it says what it is worth.
				return Wording.upgradeNext(id, level(), Store.cashPerSecond())
					or Text.fill(Strings.shop.nextLevel, { effect = Wording.upgradeLevel(id, level() + 1) })
			end,
			size = layout.effect,
			font = "body",
			color = function()
				return if locked() then Theme.colors.muted else Theme.colors.mint
			end,
			-- Smaller, rather than running under the buttons, when the cash a second it names is long.
			fit = true,
			New("UITextSizeConstraint")({ MaxTextSize = layout.effect }),
		}),
		New("Frame")({
			Name = "Level",
			BackgroundTransparency = 1,
			Position = UDim2.new(0, textLeft, 0.5, layout.row * 0.4 - layout.pip),
			Size = UDim2.fromOffset(PIPS_WIDTH, layout.pip),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 3),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			pips,
		}),

		Pressable({
			Name = "Buy",
			radius = layout.row * 0.2,
			lip = if layout == COMPACT then 4 else 6,
			fill = function()
				if maxed() then
					return Theme.fills.gold
				end
				return if affordable() then Theme.fills.green else Theme.fills.disabled
			end,
			breathe = affordable,
			Visible = function()
				return not locked()
			end,
			modifier = Anchors.set(`buy_{id}`),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(layout.button, layout.row * 0.68),
			onActivated = function()
				if not maxed() then
					-- The server says no when they can't afford it.
					Net.BuyUpgrade.fire({ id = id, max = false })
				end
			end,
			-- Held down, it keeps buying, quicker and quicker, until they can't afford the next.
			onHold = function()
				if maxed() or not affordable() then
					return false
				end
				Net.BuyUpgrade.fire({ id = id, max = false })
				return true
			end,
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 6),
			}),
			Icon({
				name = function()
					local cost = price()
					if maxed() then
						return "check"
					end
					return if cost and cost.currency == "sparks" then "sparks" else "coin"
				end,
				size = layout.price * 1.25,
				LayoutOrder = 1,
			}),
			Label({
				size = layout.price,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
				Text = function()
					local cost = price()
					if maxed() or cost == nil then
						return Strings.shop.maxed
					end
					return if cost.currency == "cash"
						then NumberFormat.cash(cost.amount)
						else NumberFormat.commas(cost.amount)
				end,
				color = function()
					return if maxed() or affordable() then Theme.colors.white else Theme.colors.short
				end,
			}),
		}),
		Pressable({
			Name = "BuyMax",
			radius = layout.row * 0.2,
			lip = if layout == COMPACT then 4 else 6,
			fill = Theme.fills.gold,
			Visible = function()
				return not locked() and not maxed() and many()
			end,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12 - layout.button - layout.between, 0.5, 0),
			Size = UDim2.fromOffset(layout.max, layout.row * 0.68),
			onActivated = function()
				Net.BuyUpgrade.fire({ id = id, max = true })
			end,
			-- What it will buy, before it's pressed: "Buy 12" over "$34K". The text keeps one size and place as the cash
			-- ticks up, so nothing in the row jumps about.
			Label({
				Name = "Levels",
				Text = function()
					return Text.fill(Strings.shop.maxLevels, { count = (maxPreview()) })
				end,
				size = layout.price * 0.8,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0.08),
				Size = UDim2.fromScale(0.86, 0.46),
			}),
			Label({
				Name = "Total",
				Text = function()
					local _, total, currency = maxPreview()
					return if currency == "sparks"
						then Text.fill(Strings.shop.maxSparks, { count = NumberFormat.commas(total) })
						else NumberFormat.cash(total)
				end,
				size = layout.price * 0.7,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(0.5, 0.92),
				Size = UDim2.fromScale(0.86, 0.38),
			}),
		}),
		New("Frame")({
			Name = "Locked",
			BackgroundTransparency = 1,
			Visible = locked,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(layout.button, layout.row * 0.8),
			Icon({
				name = "lock",
				size = layout.row * 0.42,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0),
			}),
			Label({
				Text = function()
					return lockedBy(id, level() + 1)
				end,
				size = layout.lock,
				fit = true,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(0.5, 1),
				Size = UDim2.new(1, 0, 0, layout.lock + 4),
			}),
		}),
		flash,
	})
end

return function(): any
	local layout = if Vide.untrack(Viewport.compact) then COMPACT else REGULAR
	local rows: { any } = {}
	for index, id in ids() do
		table.insert(rows, Row(id, index, layout))
	end

	local function funds(text: () -> string, icon: string, order: number): any
		return New("Frame")({
			Name = icon,
			LayoutOrder = order,
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 6),
			}),
			Icon({ name = icon, size = layout.funds, LayoutOrder = 1 }),
			Label({
				Text = text,
				size = layout.funds * 0.75,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
			}),
		})
	end

	-- Whether rows are hidden below the bottom edge, so a row cut off there reads as "scroll for more".
	local more = Vide.source(false)
	local function measure(frame: ScrollingFrame)
		more(frame.CanvasPosition.Y + frame.AbsoluteWindowSize.Y < frame.AbsoluteCanvasSize.Y - 4)
	end
	local fade = layout.row * 0.6

	return New("Frame")({
		Name = "Shop",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		New("Frame")({
			Name = "Funds",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(layout.pad + 8, layout.pad * 0.6),
			Size = UDim2.new(1, -layout.pad * 2, 0, layout.funds),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 24),
			}),
			funds(function()
				return NumberFormat.cash(Store.cash())
			end, "coin", 1),
			funds(function()
				return NumberFormat.commas(Store.sparks())
			end, "sparks", 2),
		}),
		-- Set in from the window's edges, so that the rows it clips and its scroll bar stay inside the window's rounded
		-- corners.
		ScrollBox.View({
			Name = "UpgradesBox",
			radius = layout.pad,
			thickness = 6,
			pad = { top = 6, right = 4, bottom = 10 },
			-- The rows reach the right side, and they never swell.
			bleed = { right = OUTLINE },
			Position = UDim2.fromOffset(layout.pad - ScrollBox.inset(layout.pad), layout.funds + layout.pad),
			Size = UDim2.new(1, -(layout.pad - ScrollBox.inset(layout.pad)) * 2, 1, -layout.funds - layout.pad * 2),
			frame = {
				Name = "Upgrades",
				Vide.action(function(instance: Instance)
					local frame = instance :: ScrollingFrame
					-- Opened at what Sparks buy: scrolled to the first row priced in them, once it is laid out.
					if Vide.untrack(Store.shopFocus) == "sparks" then
						Store.shopFocus(nil)
						local first = SparkShop.ids()[1]
						local index = if first then table.find(ids(), first) else nil
						if index then
							-- Every row is as tall as the next, so where it starts is known before it is laid out. The canvas
							-- grows over the first frames, and holds the scroll to what fits until then, so it is set again
							-- until it stays.
							local wanted = (index - 1) * (layout.row + layout.gap)
							task.spawn(function()
								for _ = 1, 30 do
									task.wait()
									frame.CanvasPosition = Vector2.new(0, wanted)
									if math.abs(frame.CanvasPosition.Y - wanted) < 1 then
										break
									end
								end
							end)
						end
					end
					for _, property in { "CanvasPosition", "AbsoluteWindowSize", "AbsoluteCanvasSize" } do
						frame:GetPropertyChangedSignal(property):Connect(function()
							measure(frame)
						end)
					end
					measure(frame)
				end),
			},
			New("UIListLayout")({
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, layout.gap),
			}),
			rows,
		}),
		New("Frame")({
			Name = "More",
			AnchorPoint = Vector2.new(0, 1),
			-- Over the bottom of the list and its rows' outlines, inside the window's rounded corners and clear of the
			-- scroll bar.
			Position = UDim2.new(0, layout.pad - OUTLINE, 1, -layout.pad),
			Size = UDim2.new(1, -layout.pad * 2, 0, fade),
			BackgroundColor3 = Theme.fills.panel.bottom,
			BorderSizePixel = 0,
			ZIndex = 5,
			Visible = more,
			New("UIGradient")({
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.7, 0.1),
					NumberSequenceKeypoint.new(1, 0),
				}),
			}),
			Label({
				Text = Strings.shop.more,
				size = layout.effect,
				color = Theme.colors.muted,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -2),
				Size = UDim2.new(1, 0, 0, layout.effect + 4),
				ZIndex = 6,
			}),
		}),
	})
end
