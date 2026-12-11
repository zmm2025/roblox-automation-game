--!strict
--# selene: allow(mixed_table)
-- What the shop sells: every upgrade in the content, at its next level.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Button = require("../components/Button")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Net = require(ReplicatedStorage.Net)
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Progress = require(ReplicatedStorage.Shared.rules.Progress)
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../Theme")
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")
local Wording = require("../Wording")

local REGULAR =
	{ row = 96, gap = 12, icon = 68, name = 27, effect = 20, button = 190, price = 25, pad = 18, funds = 34 }
local COMPACT = { row = 58, gap = 6, icon = 42, name = 18, effect = 13, button = 128, price = 18, pad = 10, funds = 22 }

-- Every upgrade there is, always in the same order.
local function ids(): { string }
	local list = {}
	for id in Upgrades.new() do
		table.insert(list, id)
	end
	table.sort(list)
	return list
end

-- What rules/Upgrades asks of a player's progress.
local function progress(): Progress.State
	return { tracks = Store.tracks() } :: any
end

local function Row(id: string, order: number, layout: typeof(REGULAR)): any
	local name, icon = Wording.upgrade(id)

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
	local function affordable(): boolean
		local funds = { cash = Store.cash(), sparks = Store.sparks() }
		return Upgrades.canBuy(Store.upgrades(), id, funds, progress())
	end

	return New("Frame")({
		Name = id,
		-- What's on sale comes first.
		LayoutOrder = function()
			return if onSale() then order else order + 100
		end,
		Size = UDim2.new(1, 0, 0, layout.row),
		BackgroundColor3 = Theme.colors.white,
		Shape.corner(layout.row * 0.22),
		Shape.fill(Theme.fills.panelDeep),
		Shape.outline(Theme.stroke.medium),

		Icon({
			name = icon,
			size = layout.icon,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 12, 0.5, 0),
		}),
		Label({
			Text = name,
			size = layout.name,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, layout.icon + 26, 0.5, 0),
			Size = UDim2.new(1, -layout.icon - layout.button - 50, 0, layout.name + 4),
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
		Label({
			Text = function()
				return Wording.upgradeLevel(id, if maxed() then level() else level() + 1)
			end,
			size = layout.effect,
			font = "body",
			color = Theme.colors.mint,
			Position = UDim2.new(0, layout.icon + 26, 0.5, 3),
			Size = UDim2.new(1, -layout.icon - layout.button - 50, 0, layout.effect + 4),
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
		Button({
			Name = "Buy",
			kind = "primary",
			textSize = layout.price,
			label = function()
				local cost = price()
				if maxed() then
					return Strings.shop.maxed
				elseif cost == nil or not onSale() then
					return Strings.travel.lockedFloor
				elseif cost.currency == "cash" then
					return NumberFormat.cash(cost.amount)
				end
				return `{NumberFormat.commas(cost.amount)} {Strings.currencies.sparks}`
			end,
			disabled = function()
				return not onSale()
			end,
			breathe = affordable,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(layout.button, layout.row * 0.68),
			onActivated = function()
				-- The server says no when they can't afford it.
				Net.BuyUpgrade.fire({ id = id })
			end,
		}),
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
			end, "sparkle", 2),
		}),
		New("ScrollingFrame")({
			Name = "Upgrades",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(0, layout.funds + layout.pad),
			Size = UDim2.new(1, 0, 1, -layout.funds - layout.pad - 6),
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 8,
			ScrollBarImageColor3 = Theme.colors.muted,
			New("UIPadding")({
				PaddingLeft = UDim.new(0, layout.pad),
				PaddingRight = UDim.new(0, layout.pad),
				PaddingTop = UDim.new(0, 6),
				PaddingBottom = UDim.new(0, 10),
			}),
			New("UIListLayout")({
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, layout.gap),
			}),
			rows,
		}),
	})
end
