--!strict
--# selene: allow(mixed_table)
-- The heads-up display: cash top left, the menu on the left edge, events top centre, the order and the
-- depth gauge on the right, and build mode along the bottom.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local BoostChips = require("./BoostChips")
local BuildBar = require("./BuildBar")
local BuildButtons = require("./BuildButtons")
local BuildMode = require("../../build/BuildMode")
local Button = require("../components/Button")
local ConfigPicker = require("./ConfigPicker")
local CashDisplay = require("./CashDisplay")
local DepthGauge = require("./DepthGauge")
local EventChip = require("./EventChip")
local FuelHint = require("./FuelHint")
local Guide = require("../../guide/Guide")
local IconButton = require("../components/IconButton")
local Motion = require("../Motion")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local New = require("../New")
local OrderCard = require("./OrderCard")
local PowerMeter = require("./PowerMeter")
local RecipeBook = require(ReplicatedStorage.Shared.rules.RecipeBook)
local Rail = require("./Rail")
local RushCard = require("./RushCard")
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local StuckChip = require("./StuckChip")
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local TopRow = require("../TopRow")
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
	orderHeight = 132,
	-- The Rush Quest card sits under the order card, clear of the depth gauge.
	rushRight = 152,
	power = 40,
	boost = 34,
	event = 42,
	fuel = 30,
	stuck = 46,
	barBottom = 18,
	-- How tall the build bar is.
	barHeight = 214,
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
	orderHeight = 74,
	rushRight = 96,
	power = 26,
	boost = 24,
	event = 28,
	fuel = 22,
	stuck = 30,
	barBottom = 4,
	barHeight = 135,
	-- Keeps things in the middle clear of those on the right, which stick out further than those on the left.
	centreShift = -34,
}

-- The top middle: what is in the way there comes from TopRow, and these are the widths of its chips, from their words.
local POWER_WIDTH = { compact = 182, regular = 296 }
local ROW_GAP = 6
-- How big the Rush card is drawn in build mode.
local RUSH_BUILDING_SCALE = 0.75

local function textWidth(text: string, size: number): number
	return TextService:GetTextSize(text, size, Enum.Font.FredokaOne, Vector2.new(4000, 400)).X
end

-- As Chip lays it out: padding, an icon, and its words at half its height.
local function chipWidth(height: number, texts: { string }): number
	local width = height * (0.22 + 0.42 + 0.82)
	for _, text in texts do
		width += height * 0.18 + textWidth(text, height * 0.5)
	end
	-- For the outline.
	return math.ceil(width + 4)
end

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

	-- Where the event chip, the power meter and the boost chips go, and in which form.
	local topRow = Vide.derive(function(): { [string]: TopRow.Placed }
		local size = Viewport.size()
		local items: { TopRow.Item } = {}
		if Store.event() then
			local forms = {}
			for form = 1, 3 do
				local name, time = EventChip.texts(form)
				local texts = {}
				if name then
					table.insert(texts, name)
				end
				if time then
					table.insert(texts, time)
				end
				local go = if EventChip.hasGo() then layout.event * (EventChip.GO_WIDTH + 0.18) else 0
				table.insert(forms, { width = chipWidth(layout.event, texts) + go, height = layout.event })
			end
			table.insert(items, { id = "event", forms = forms })
		end
		if Store.power() then
			local width = if compact then POWER_WIDTH.compact else POWER_WIDTH.regular
			table.insert(items, { id = "power", forms = { { width = width, height = layout.power } } })
			if FuelHint.isShown() then
				local fuelWidth = chipWidth(layout.fuel, FuelHint.texts()) + FuelHint.extraWidth(layout.fuel)
				local form = { width = fuelWidth, height = layout.fuel }
				table.insert(items, { id = "fuel", forms = { form } })
			end
		end
		local vein, charge = BoostChips.texts()
		local widths = {}
		for _, texts in { vein, charge } :: { { string }? } do
			if texts then
				table.insert(widths, chipWidth(layout.boost, texts))
			end
		end
		if #widths == 2 then
			table.insert(items, {
				id = "boosts",
				forms = {
					{ width = widths[1] + 8 + widths[2], height = layout.boost },
					{ width = math.max(widths[1], widths[2]), height = layout.boost * 2 + 6 },
				},
			})
		elseif #widths == 1 then
			table.insert(items, { id = "boosts", forms = { { width = widths[1], height = layout.boost } } })
		end
		if StuckChip.isShown() then
			local width = chipWidth(layout.stuck, StuckChip.texts())
			table.insert(items, { id = "stuck", forms = { { width = width, height = layout.stuck } } })
		end
		local shown = {
			order = not Store.buildActive() and Store.order() ~= nil,
			rush = not Store.buildActive() and Store.rush() ~= nil,
			gauge = true,
		}
		return TopRow.place({
			width = size.X,
			centre = size.X / 2 + layout.centreShift,
			top = top,
			gap = ROW_GAP,
			obstacles = TopRow.obstacles(compact, size.X, size.Y, shown),
			items = items,
		})
	end)
	Vide.effect(function()
		local bottom = 0
		for _, placed in topRow() do
			bottom = math.max(bottom, placed.y + placed.height)
		end
		Viewport.topRowBottom(bottom)
	end)
	local function placedAt(id: string): () -> UDim2
		return function()
			local placed = topRow()[id]
			return if placed then UDim2.fromOffset(placed.x, placed.y) else UDim2.fromOffset(0, top)
		end
	end
	-- The top middle of where something goes, for what grows from there as it comes in.
	local function placedMiddle(id: string): () -> UDim2
		return function()
			local placed = topRow()[id]
			return if placed then UDim2.fromOffset(placed.x + placed.width / 2, placed.y) else UDim2.fromOffset(0, top)
		end
	end
	local function formOf(id: string): () -> number
		return function()
			local placed = topRow()[id]
			return if placed then placed.form else 1
		end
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

		EventChip.View({
			height = layout.event,
			form = formOf("event"),
			Position = placedAt("event"),
		}),

		PowerMeter({
			compact = compact,
			Position = placedAt("power"),
		}),

		FuelHint.View({
			height = layout.fuel,
			Position = placedAt("fuel"),
		}),

		BoostChips.View({
			height = layout.boost,
			stacked = function()
				return formOf("boosts")() == 2
			end,
			Position = placedAt("boosts"),
		}),

		StuckChip.View({
			height = layout.stuck,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = placedMiddle("stuck"),
		}),

		-- Still there, smaller, in build mode: a Rush runs on while the player builds.
		sliding(
			"RushSlide",
			function()
				return Store.rush() ~= nil
			end,
			Vector2.new(520, 0),
			New("Frame")({
				Name = "Rush",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(1, 0),
				AutomaticSize = Enum.AutomaticSize.XY,
				Position = function()
					local below = if Store.order() and notBuilding() then top + layout.orderHeight + 8 else top
					return UDim2.new(1, -layout.rushRight, 0, below)
				end,
				New("UIScale")({
					Motion.animate({
						Scale = function()
							return if building() then RUSH_BUILDING_SCALE else 1
						end,
					}, Theme.motion.travel),
				}),
				RushCard({
					compact = compact,
					-- The Collection, at how to make what it asks for.
					onActivated = function()
						local rush = Store.rush()
						local item = if rush and not rush.won then RecipeBook.itemFor(rush.item) else nil
						if item then
							Store.openCodex(item)
						end
					end,
				}),
			})
		),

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
				-- While the quest is on: the Collection, at how to make what it asks for. Once it's done: points at what
				-- is holding it up.
				onActivated = function()
					local item = RecipeBook.questTarget(Store.order())
					if item then
						Store.openCodex(item)
					else
						Guide.track()
					end
				end,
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

		ConfigPicker({
			compact = compact,
			onPick = BuildMode.configure,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, layout.centreShift, 1, -layout.barBottom - layout.barHeight - 10),
		}),

		-- After a Recore: build this floor again from its blueprint.
		Button({
			Name = "Rebuild",
			label = function()
				local rebuild = Store.rebuild()
				local price = if rebuild then math.max(rebuild.price, 0) else 0
				if rebuild and rebuild.left > 0 then
					-- Only part of it can be paid for now, such as the free belts: say what the rest will cost.
					return Text.fill(
						Strings.build.rebuild.partial,
						{ cash = NumberFormat.cash(price), left = NumberFormat.cash(rebuild.left) }
					)
				end
				return Text.fill(Strings.build.rebuild.price, { cash = NumberFormat.cash(price) })
			end,
			icon = "copy",
			kind = "primary",
			breathe = function()
				local rebuild = Store.rebuild()
				return rebuild ~= nil and rebuild.price <= Store.cash()
			end,
			textSize = if compact then 16 else 24,
			Visible = function()
				local target = Store.buildTarget()
				local picking = target ~= nil and Settings.isConfigurable(target.typeId)
				return Store.buildActive() and Store.rebuild() ~= nil and not picking
			end,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, layout.centreShift, 1, -layout.barBottom - layout.barHeight - 10),
			Size = UDim2.fromOffset(if compact then 220 else 320, if compact then 46 else 66),
			onActivated = BuildMode.rebuild,
		}),

		BuildButtons.View({ compact = compact, margin = margin }),
	})
end

return function(): any
	return New("Frame")({
		Name = "All",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = function()
			return Store.cinematic() == nil
		end,
		Vide.switch(Viewport.compact)({
			[true] = function()
				return Layout(true)
			end,
			[false] = function()
				return Layout(false)
			end,
		}),
	})
end
