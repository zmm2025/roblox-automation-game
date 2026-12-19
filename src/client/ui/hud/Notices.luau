--!strict
--# selene: allow(mixed_table)
-- The notices, in the lane they share down the right edge (see Lane): what was just earned, the chip for a stuck line,
-- and one toast at a time. The chip that asks to look at a rare find is RevealView's, and goes in the same lane. They
-- are apart from the rest of the HUD so that a toast can show while a screen is open, along the top, though never over
-- the screen's panel.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Lane = require("./Lane")
local Measure = require("../Measure")
local Motion = require("../Motion")
local New = require("../New")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local StuckChip = require("./StuckChip")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

local FILLS: { [string]: Theme.Fill } = {
	info = Theme.fills.blue,
	success = Theme.fills.green,
	rare = Theme.fills.gold,
	warning = Theme.fills.red,
}

-- A rare find's toast, by its variant: each in its own colour.
local VARIANT_FILLS: { [string]: Theme.Fill } = {
	shiny = { top = Color3.fromHex("#b5fbff"), bottom = Color3.fromHex("#22c3d6"), lip = Color3.fromHex("#0d6f85") },
	golden = Theme.fills.gold,
	prismatic = Theme.fills.pink,
	voidheart = Theme.fills.purple,
}

local LEAVE_SECONDS = Theme.motion.panelOut.Time + 0.02

local function Toast(toast: () -> Store.Toast, look: Lane.Look, present: () -> boolean): any
	local first = toast()
	local icon = first.icon
	local grown = Lane.VARIANT_SCALE[first.variant or ""] or 1
	local room = Lane.toastTextWidth(look, first)
	local wide = Measure.text(first.text, look.toastText)
	local wraps = wide > room
	local height = if wraps then look.toastTall else look.toast
	-- Where it last was, which it keeps while it leaves.
	local top = 0
	local function shown(): boolean
		return present() and not Lane.current().hidden
	end
	return New("Frame")({
		Name = "Toast",
		AnchorPoint = function()
			return if Lane.current().over then Vector2.new(0.5, 0) else Vector2.new(1, 0)
		end,
		Position = function()
			local now = Lane.current()
			top = now.toast or top
			return UDim2.fromOffset(now.right, top)
		end,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, height),
		BackgroundColor3 = Theme.colors.white,
		ZIndex = 5,
		Shape.corner(if wraps then height * 0.28 else height * 0.5),
		Shape.fill(VARIANT_FILLS[first.variant or ""] or FILLS[first.tone]),
		Shape.outline(Theme.stroke.medium),
		New("UIScale")({
			Motion.animate({
				Scale = function()
					return if shown() then grown * Lane.current().scale else 0
				end,
			}, function()
				return if shown() then Theme.motion.panelIn else Theme.motion.panelOut
			end),
		}),
		New("UIPadding")({
			PaddingLeft = UDim.new(0, look.toast * 0.22),
			PaddingRight = UDim.new(0, look.toast * 0.36),
		}),
		New("UIListLayout")({
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, look.toast * 0.16),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),

		if icon then Icon({ name = icon, size = look.toast * 0.76, LayoutOrder = 1 }) else nil,
		Label({
			Text = function()
				return toast().text
			end,
			size = look.toastText,
			TextWrapped = wraps,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(0, math.ceil(math.min(wide, room)) + 2, 1, 0),
			LayoutOrder = 2,
		}),
		Label({
			Text = function()
				return `×{toast().count}`
			end,
			size = look.toastText,
			color = Theme.colors.mint,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 3,
			Visible = function()
				return toast().count > 1
			end,
			New("UIScale")({
				Motion.popWhen(function()
					return toast().count
				end, 1.4),
			}),
		}),
	})
end

-- What was just earned: a title, and each amount on its own line. It stays until its time is up or it's tapped.
local function Summary(look: Lane.Look): any
	local shownOne = Vide.source(nil :: Store.Summary?)
	Vide.effect(function()
		local summary = Store.summary()
		if summary then
			shownOne(summary)
		end
	end)
	local top = 0
	local function present(): boolean
		local now = Lane.current()
		return Store.summary() ~= nil and now.summary ~= nil and not now.hidden
	end
	local pad = look.summaryPad
	local icon = math.floor(look.summaryLine * 0.82)
	return New("TextButton")({
		Name = "Summary",
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		AnchorPoint = Vector2.new(1, 0),
		Position = function()
			local now = Lane.current()
			top = now.summary or top
			return UDim2.fromOffset(now.right, top)
		end,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = function()
			local summary = shownOne()
			return UDim2.fromOffset(0, if summary then Lane.summaryHeight(look, summary) else look.summaryTitle)
		end,
		BackgroundColor3 = Theme.colors.white,
		Visible = Motion.linger(present, Theme.motion.panelOut.Time),
		Activated = Store.dismissSummary,
		ZIndex = 4,
		Shape.corner(look.summaryLine * 0.5),
		Shape.fill(Theme.fills.panel),
		Shape.outline(Theme.stroke.medium, Theme.colors.mint),
		New("UIScale")({
			Motion.animate({
				Scale = function()
					return if present() then Lane.current().scale else 0
				end,
			}, function()
				return if present() then Theme.motion.panelIn else Theme.motion.panelOut
			end),
		}),
		New("UIPadding")({
			PaddingLeft = UDim.new(0, pad * 1.4),
			PaddingRight = UDim.new(0, pad * 1.8),
			PaddingTop = UDim.new(0, pad),
			PaddingBottom = UDim.new(0, pad),
		}),
		New("UIListLayout")({
			HorizontalAlignment = Enum.HorizontalAlignment.Left,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Label({
			Name = "Title",
			Text = function()
				local summary = shownOne()
				return if summary then summary.title else ""
			end,
			size = look.summaryTitle * 0.74,
			color = Theme.colors.gold,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, look.summaryTitle),
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 0,
		}),
		function()
			local summary = shownOne()
			local parts: { Store.SummaryPart } = if summary then summary.parts else {}
			local lines = {}
			for index, part in parts do
				table.insert(
					lines,
					New("Frame")({
						Name = "Line",
						BackgroundTransparency = 1,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromOffset(0, look.summaryLine),
						LayoutOrder = index,
						New("UIListLayout")({
							FillDirection = Enum.FillDirection.Horizontal,
							VerticalAlignment = Enum.VerticalAlignment.Center,
							Padding = UDim.new(0, look.summaryLine * 0.25),
							SortOrder = Enum.SortOrder.LayoutOrder,
						}),
						Icon({ name = part.icon, size = icon, LayoutOrder = 1 }),
						Label({
							Text = part.text,
							size = look.summaryLine * 0.72,
							AutomaticSize = Enum.AutomaticSize.X,
							Size = UDim2.fromScale(0, 1),
							LayoutOrder = 2,
						}),
					})
				)
			end
			return lines
		end,
	})
end

local function Layer(look: Lane.Look): any
	local stuckTop = 0
	return New("Frame")({
		Name = "Notices",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Summary(look),
		StuckChip.View({
			height = look.stuck,
			scale = function()
				return Lane.current().scale
			end,
			AnchorPoint = Vector2.new(1, 0),
			Position = function()
				local now = Lane.current()
				stuckTop = now.stuck or stuckTop
				return UDim2.fromOffset(now.right, stuckTop)
			end,
		}),
		Vide.indexes(Store.toasts, function(toast: any, _: any, present: any): any
			return Toast(toast, look, present), LEAVE_SECONDS
		end),
	})
end

return function(): any
	Vide.effect(function()
		Store.holdToasts(Lane.current().hidden)
	end)
	return Vide.switch(Viewport.compact)({
		[true] = function()
			return Layer(Lane.COMPACT)
		end,
		[false] = function()
			return Layer(Lane.REGULAR)
		end,
	})
end
