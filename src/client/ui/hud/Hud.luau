--!strict
--# selene: allow(mixed_table)
-- The heads-up display: cash top left, the menu on the left edge, events and toasts top centre, the order and the
-- depth gauge on the right, and build mode along the bottom.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildBar = require("./BuildBar")
local BuildButtons = require("./BuildButtons")
local CashDisplay = require("./CashDisplay")
local DepthGauge = require("./DepthGauge")
local EventChip = require("./EventChip")
local IconButton = require("../components/IconButton")
local Motion = require("../Motion")
local New = require("../New")
local OrderCard = require("./OrderCard")
local Rail = require("./Rail")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../Theme")
local Toasts = require("../components/Toasts")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

local REGULAR = {
	margin = 18,
	top = 8,
	railTop = 168,
	gear = 60,
	-- Below the order card, which the marker for layer 1 would overlap.
	gaugeTop = 158,
	gaugeGap = 18,
	gaugeWidth = 124,
	orderRight = 94,
	event = 42,
	toast = 50,
	toastTop = 64,
	barBottom = 18,
	centreShift = 0,
}
local COMPACT = {
	margin = 8,
	top = 2,
	railTop = 72,
	gear = 0,
	gaugeTop = 4,
	gaugeGap = 8,
	gaugeWidth = 78,
	orderRight = 96,
	event = 28,
	toast = 32,
	toastTop = 36,
	barBottom = 4,
	-- Keeps things in the middle clear of those on the right, which stick out further than those on the left.
	centreShift = -34,
}

-- A full-size layer that slides off towards `away` while it isn't shown.
local function sliding(name: string, shown: () -> boolean, away: Vector2, child: any): any
	return New("Frame")({
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = Motion.linger(shown, Theme.motion.slideOut.Time),
		Motion.animate({
			Position = function()
				return if shown() then UDim2.fromOffset(0, 0) else UDim2.fromOffset(away.X, away.Y)
			end,
		}, function()
			return if shown() then Theme.motion.slideIn else Theme.motion.slideOut
		end),
		child,
	})
end

local function Layout(compact: boolean): any
	local layout = if compact then COMPACT else REGULAR
	local margin, top = layout.margin, layout.top

	local function building(): boolean
		return Store.buildActive()
	end
	local function notBuilding(): boolean
		return not Store.buildActive()
	end

	-- The depth gauge stops above the buttons in the corner.
	local function gaugeHeight(): number
		local jump = Viewport.jumpButton()
		local buttons = if jump then jump.top else Viewport.size().Y - margin - BuildButtons.size(compact)
		return buttons - layout.gaugeGap - layout.gaugeTop
	end

	return New("Frame")({
		Name = if compact then "Compact" else "Regular",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),

		CashDisplay({ compact = compact, Position = UDim2.fromOffset(margin, top) }),

		sliding(
			"RailSlide",
			notBuilding,
			Vector2.new(-260, 0),
			Rail({ compact = compact, Position = UDim2.fromOffset(margin, layout.railTop) })
		),

		EventChip({
			height = layout.event,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, layout.centreShift, 0, top),
		}),
		Toasts({
			height = layout.toast,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, layout.centreShift, 0, layout.toastTop),
			ZIndex = 5,
		}),

		sliding(
			"OrderSlide",
			function()
				return notBuilding() and Store.order() ~= nil
			end,
			Vector2.new(520, 0),
			OrderCard({
				compact = compact,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -layout.orderRight, 0, top),
				-- Pointing at the bottleneck comes with the world.
				onActivated = function() end,
			})
		),

		if layout.gear > 0
			then IconButton({
				Name = "Settings",
				icon = "gear",
				size = layout.gear,
				fill = Theme.fills.blue,
				tooltip = Strings.hud.settings,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -margin, 0, top),
				onActivated = function()
					Store.toggleScreen("settings")
				end,
			})
			else nil,

		-- The buttons for building by touch need its space.
		sliding(
			"GaugeSlide",
			function()
				return notBuilding() or not (compact or Store.inputMode() == "touch")
			end,
			Vector2.new(160, 0),
			DepthGauge({
				compact = compact,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -margin, 0, layout.gaugeTop),
				Size = function()
					return UDim2.fromOffset(layout.gaugeWidth, gaugeHeight())
				end,
			})
		),

		sliding(
			"BuildSlide",
			building,
			Vector2.new(0, 320),
			BuildBar({
				compact = compact,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, layout.centreShift, 1, -layout.barBottom),
			})
		),

		BuildButtons.View({ compact = compact, margin = margin }),
	})
end

return function(): any
	return Vide.switch(Viewport.compact)({
		[true] = function()
			return Layout(true)
		end,
		[false] = function()
			return Layout(false)
		end,
	})
end
