--!strict
--# selene: allow(mixed_table)
-- The heads-up display. Everything that stays on the screen keeps to its edges and to the free part of Roblox's top bar,
-- so that the middle is clear: the cash and the bag top left under Roblox's buttons, the menu down the left edge, a row
-- of status chips along the top, the Core Quest and Rush cards top right with the gear in the corner and the layer
-- buttons under it, and build mode's bar along the bottom. HudLayout says where each thing goes and TopRow places the
-- chips; this draws them there.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BagMeter = require("./BagMeter")
local BoostChips = require("./BoostChips")
local BuildBar = require("./BuildBar")
local BuildButtons = require("./BuildButtons")
local BuildCursor = require("./BuildCursor")
local BuildMode = require("../../build/BuildMode")
local Button = require("../components/Button")
local ConfigPicker = require("./ConfigPicker")
local CashDisplay = require("./CashDisplay")
local DepthGauge = require("./DepthGauge")
local EventChip = require("./EventChip")
local FuelHint = require("./FuelHint")
local Guide = require("../../guide/Guide")
local Hints = require("../../input/Hints")
local HudLayout = require("../HudLayout")
local IconButton = require("../components/IconButton")
local KeyHint = require("../components/KeyHint")
local Lane = require("./Lane")
local LayersPanel = require("./LayersPanel")
local Motion = require("../Motion")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local New = require("../New")
local OrderCard = require("./OrderCard")
local OrderSlim = require("./OrderSlim")
local Placed = require("./Placed")
local PowerMeter = require("./PowerMeter")
local RecipeBook = require(ReplicatedStorage.Shared.rules.RecipeBook)
local Rail = require("./Rail")
local RushCard = require("./RushCard")
local RushSlim = require("./RushSlim")
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local TopRow = require("../TopRow")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")
local WorldLabels = require("../WorldLabels")

-- Whether the button that builds a floor again shows, over the build bar.
local function rebuildShown(): boolean
	local target = Store.buildTarget()
	local picking = target ~= nil and Settings.isConfigurable(target.typeId)
	return Store.buildActive() and Store.rebuild() ~= nil and not picking
end

-- A full-size layer that slides off towards `away` while it isn't shown.
local function sliding(name: string, shown: () -> boolean, away: Vector2 | () -> Vector2, child: any): any
	return New("Frame")({
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = Motion.linger(shown, Theme.motion.slideOut.Time),
		Motion.animate({
			Position = function()
				local offset = if type(away) == "function" then away() else away
				return if shown() then UDim2.fromOffset(0, 0) else UDim2.fromOffset(offset.X, offset.Y)
			end,
		}, function()
			return if shown() then Theme.motion.slideIn else Theme.motion.slideOut
		end),
		child,
	})
end

-- One of a card's two forms, full or slim, that slides in from `away` while `shown`. When the other form comes it goes
-- at once, so that the two are never both on the screen; it slides off only when the card itself goes.
local function swapping(name: string, shown: () -> boolean, other: () -> boolean, away: Vector2, child: any): any
	local lingering = Motion.linger(shown, Theme.motion.slideOut.Time)
	return New("Frame")({
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = function()
			return shown() or (lingering() and not other())
		end,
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
	local look = HudLayout.of(compact)

	local function building(): boolean
		return Store.buildActive()
	end
	local function notBuilding(): boolean
		return not Store.buildActive()
	end

	local placed = Vide.derive(Placed.now)

	-- Where the chips along the top go, and in which form: the event, the Hyper Vein, the overcharged floor, the power
	-- meter and the fuel hint, side by side.
	local chips = Vide.derive(function(): { [string]: TopRow.Placed }
		local now = placed()
		local items: { TopRow.Item } = {}
		if EventChip.isShown() then
			table.insert(items, { id = "event", forms = EventChip.forms(look.chip) })
		end
		if Store.vein() then
			table.insert(items, { id = "vein", forms = BoostChips.veinForms(look.chip) })
		end
		if Store.overcharge() then
			table.insert(items, { id = "overcharge", forms = BoostChips.chargeForms(look.chip) })
		end
		if Store.power() then
			table.insert(items, { id = "power", forms = PowerMeter.forms(compact) })
			if FuelHint.isShown() then
				table.insert(items, { id = "fuel", forms = FuelHint.forms(look.chip) })
			end
		end
		return HudLayout.placeChips(compact, Viewport.size().X, now, items)
	end)
	-- For the pointers at the edge of the screen, which keep under the row.
	Vide.effect(function()
		local all = {}
		for _, chip in chips() do
			table.insert(
				all,
				{ left = chip.x, top = chip.y, right = chip.x + chip.width, bottom = chip.y + chip.height }
			)
		end
		Placed.chips(all)
		Placed.chipsFoot(TopRow.bottom(chips()))
	end)
	-- While a screen is open, the guide's line or a toast goes where the row of chips is: the row is hidden then, so that
	-- it doesn't show behind. It stays hidden until what was there has shrunk away, and while one makes way for the next,
	-- and is back at once when the screen closes.
	local stripTaken = Motion.linger(function()
		return Placed.guideOver() or Lane.toastOverScreen()
	end, Lane.LEAVE_SECONDS + 0.05)
	local function chipsShown(): boolean
		return Store.screen() == nil or not stripTaken()
	end
	local function chipAt(id: string): () -> UDim2
		-- Where it last was, for a chip that is on its way out.
		local last = UDim2.fromOffset(0, look.top)
		return function()
			local chip = chips()[id]
			if chip then
				last = UDim2.fromOffset(chip.x, chip.y)
			end
			return last
		end
	end
	local function formOf(id: string): () -> number
		return function()
			local chip = chips()[id]
			return if chip then chip.form else 1
		end
	end

	local function at(rect: () -> HudLayout.Rect?, fallback: UDim2): () -> UDim2
		local last = fallback
		return function()
			local found = rect()
			if found then
				last = UDim2.fromOffset(found.left, found.top)
			end
			return last
		end
	end
	-- The top right corner of where the cards go.
	local function cardCorner(): UDim2
		local order = placed().order
		return UDim2.fromOffset(if order then order.right else placed().lane.right, look.top)
	end
	-- The top right corner of where the Rush card goes, under the Core Quest.
	local lastRush = UDim2.fromOffset(0, look.top)
	local function rushCorner(): UDim2
		local rush = placed().rush
		if rush then
			lastRush = UDim2.fromOffset(rush.right, rush.top)
		end
		return lastRush
	end
	-- The Collection, at how to make what the Rush Quest asks for.
	local function openRush()
		local rush = Store.rush()
		local item = if rush and not (rush.won or rush.missed) then RecipeBook.itemFor(rush.item) else nil
		if item then
			Store.openCodex(item)
		end
	end
	local barHeight = look.bar.tip + look.bar.tipGap + look.bar.slotHeight
	local overBar = UDim2.new(0.5, look.centreShift, 1, -look.bar.bottom - barHeight - HudLayout.OVER_BAR)

	return New("Frame")({
		Name = if compact then "Compact" else "Regular",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),

		CashDisplay({
			compact = compact,
			Position = function()
				local cash = placed().cash
				return UDim2.fromOffset(cash.left, cash.top)
			end,
		}),
		BagMeter({
			width = look.bag.width,
			height = look.bag.height,
			Position = function()
				local bag = placed().bag
				return UDim2.fromOffset(bag.left, bag.top)
			end,
		}),

		sliding(
			"RailSlide",
			notBuilding,
			Vector2.new(-320, 0),
			Rail.View({
				compact = compact,
				Position = function()
					local rail = placed().rail
					return UDim2.fromOffset(rail.left, rail.top)
				end,
			})
		),
		-- The build tools: by touch and on a phone where the menu was, and otherwise in the bottom-right corner, where the
		-- hammer was. They slide in from that side.
		sliding(
			"ToolsSlide",
			building,
			function()
				return if HudLayout.toolsLeft(compact, Store.inputMode() == "touch")
					then Vector2.new(-320, 0)
					else Vector2.new(320, 0)
			end,
			BuildBar.Tools({
				compact = compact,
				Position = at(function()
					return placed().tools
				end, UDim2.fromOffset(look.margin, 120)),
			})
		),

		New("Frame")({
			Name = "Chips",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Visible = chipsShown,
			EventChip.View({ height = look.chip, form = formOf("event"), Position = chipAt("event") }),
			BoostChips.Vein({ height = look.chip, form = formOf("vein"), Position = chipAt("vein") }),
			BoostChips.Overcharge({
				height = look.chip,
				form = formOf("overcharge"),
				Position = chipAt("overcharge"),
			}),
			PowerMeter.View({ compact = compact, form = formOf("power"), Position = chipAt("power") }),
			FuelHint.View({ height = look.chip, form = formOf("fuel"), Position = chipAt("fuel") }),
		}),

		-- The Rush Quest under the Core Quest: its card, or its slim line while building, as the Core Quest goes slim too.
		swapping(
			"RushSlide",
			function()
				return notBuilding() and Store.rush() ~= nil
			end,
			function()
				return building() and Store.rush() ~= nil
			end,
			Vector2.new(520, 0),
			RushCard({
				compact = compact,
				AnchorPoint = Vector2.new(1, 0),
				Position = rushCorner,
				onActivated = openRush,
			})
		),
		swapping(
			"RushSlimSlide",
			function()
				return building() and Store.rush() ~= nil
			end,
			function()
				return notBuilding() and Store.rush() ~= nil
			end,
			Vector2.new(520, 0),
			RushSlim({
				compact = compact,
				AnchorPoint = Vector2.new(1, 0),
				Position = rushCorner,
				onActivated = openRush,
			})
		),

		swapping(
			"OrderSlide",
			function()
				return notBuilding() and Store.order() ~= nil
			end,
			function()
				return building() and Store.order() ~= nil
			end,
			Vector2.new(520, 0),
			OrderCard({
				compact = compact,
				AnchorPoint = Vector2.new(1, 0),
				Position = cardCorner,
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
		-- The quest stays in sight while building, as one slim line.
		swapping(
			"OrderSlimSlide",
			function()
				return building() and Store.order() ~= nil
			end,
			function()
				return notBuilding() and Store.order() ~= nil
			end,
			Vector2.new(520, 0),
			OrderSlim({
				compact = compact,
				AnchorPoint = Vector2.new(1, 0),
				Position = cardCorner,
				onActivated = Guide.track,
			})
		),

		IconButton({
			Name = "Settings",
			icon = "gear",
			size = look.gear,
			fill = Theme.fills.blue,
			tooltip = Strings.hud.settings,
			Position = function()
				local gear = placed().gear
				return UDim2.fromOffset(gear.left, gear.top)
			end,
			onActivated = function()
				Store.toggleScreen("settings")
			end,
			-- The d-pad's down opens it on a gamepad. Small, in its bottom corner, where the round gear leaves room: over
			-- it is Roblox's top bar, and under it the Top Level button.
			KeyHint({
				action = "OpenSettings",
				size = if compact then 13 else 16,
				gamepadOnly = true,
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, -10, 1, 4),
				ZIndex = 6,
			}),
		}),

		-- The buttons for building by touch need its space.
		sliding(
			"GaugeSlide",
			function()
				return notBuilding() or not (compact or Store.inputMode() == "touch")
			end,
			Vector2.new(160, 0),
			DepthGauge({
				compact = compact,
				Position = function()
					local gauge = placed().gauge
					return UDim2.fromOffset(gauge.left, gauge.top)
				end,
				Size = function()
					local gauge = placed().gauge
					return UDim2.fromOffset(gauge.right - gauge.left, math.max(gauge.bottom - gauge.top, 0))
				end,
			})
		),

		-- On a phone, the panel of layers that the button there opens, beside it.
		if compact
			then LayersPanel.View({
				Position = function()
					local layers = placed().layers :: HudLayout.Rect
					return UDim2.fromOffset(layers.right, layers.top)
				end,
				Size = UDim2.fromOffset(HudLayout.layersSize(true)),
			})
			else nil,

		sliding(
			"BuildSlide",
			building,
			Vector2.new(0, 320),
			BuildBar.View({
				compact = compact,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, look.centreShift, 1, -look.bar.bottom),
			})
		),

		ConfigPicker({
			compact = compact,
			onPick = BuildMode.configure,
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
			Visible = rebuildShown,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = overBar,
			Size = UDim2.fromOffset(look.rebuild.width, look.rebuild.height),
			onActivated = BuildMode.rebuild,
		}),

		BuildButtons.View({ compact = compact }),
		BuildCursor(),
	})
end

return function(): any
	-- Words floating in the world aren't drawn under the HUD: see HudLayout.keepOut.
	Vide.effect(function()
		if Store.cinematic() ~= nil then
			WorldLabels.setKeepOut({}, {}, nil)
			return
		end
		local size, compact, building = Viewport.size(), Viewport.compact(), Store.buildActive()
		local scale, from = Viewport.scale(), Viewport.origin()
		local function pixels(rect: HudLayout.Rect): HudLayout.Rect
			return {
				left = from.X + rect.left * scale,
				top = from.Y + rect.top * scale,
				right = from.X + rect.right * scale,
				bottom = from.Y + rect.bottom * scale,
			}
		end
		local over = Placed.picker()
		if over == nil and rebuildShown() then
			local button = HudLayout.of(compact).rebuild
			over = HudLayout.overBar(compact, { width = size.X, height = size.Y }, button.width, button.height)
		end
		local areas = {}
		local out = HudLayout.keepOut(Placed.now(), {
			compact = compact,
			width = size.X,
			height = size.Y,
			strip = Viewport.strip(),
			building = building,
			touch = Store.inputMode() == "touch",
			jump = Placed.jump(),
			holding = Hints.isHolding(),
			chips = Placed.chips(),
			layersOpen = Store.layersOpen(),
			overBar = over,
		})
		for _, rect in out do
			table.insert(areas, pixels(rect))
		end
		-- A button in the world moves aside for what comes and goes at the bottom, and for Roblox's jump button, too.
		local also = {}
		for _, rect in { Lane.newCard(size, compact), Placed.jump() } :: { HudLayout.Rect? } do
			if rect then
				table.insert(also, pixels(rect))
			end
		end
		WorldLabels.setKeepOut(areas, also, pixels({ left = 0, top = 0, right = size.X, bottom = size.Y }))
	end)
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
