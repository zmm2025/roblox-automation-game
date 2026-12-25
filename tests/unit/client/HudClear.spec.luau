--!strict
--# selene: allow(mixed_table)
-- What comes and goes on the HUD never covers the rest of it: the banner and the guide's line, with either form of the
-- quest card, the Rush card, a Sorter's or a Cargo Tube's choices and a tip, at every size of screen; the guide's arrow
-- never lies over anything that can be pressed, nor behind a part's card, nor, at a layer's button, over the guide's
-- line or the mark of the layer the player is on; and neither does the arrow at the edge of the
-- screen, nor what it says. The real guide and banner are run, with the rest of the HUD where HudLayout puts it.

local CardSpot = require("../../../src/client/ui/CardSpot")
local EdgeAim = require("../../../src/client/ui/EdgeAim")
local HudLayout = require("../../../src/client/ui/HudLayout")
local PickerLayout = require("../../../src/client/ui/hud/PickerLayout")
local Scaling = require("../../../src/client/ui/Scaling")
local Visuals = require("../../../src/shared/content/Visuals")
local harness = require("../../harness")
local roblox = require("@lune/roblox") :: any
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

type Rect = HudLayout.Rect
type Screen = { width: number, height: number, touch: boolean }

-- Phones, less any notch, tablets, and windows on a computer.
local SCREENS: { Screen } = {
	{ width = 667, height = 375, touch = true },
	{ width = 750, height = 369, touch = true },
	{ width = 780, height = 360, touch = true },
	{ width = 800, height = 360, touch = true },
	{ width = 814, height = 409, touch = true },
	{ width = 844, height = 390, touch = true },
	{ width = 915, height = 412, touch = true },
	{ width = 932, height = 430, touch = true },
	{ width = 1024, height = 768, touch = true },
	{ width = 1180, height = 820, touch = true },
	{ width = 1280, height = 720, touch = false },
	{ width = 1366, height = 650, touch = false },
	{ width = 1366, height = 768, touch = false },
	{ width = 1528, height = 488, touch = false },
	{ width = 1528, height = 546, touch = false },
	{ width = 1920, height = 1080, touch = false },
	{ width = 2560, height = 1080, touch = false },
	{ width = 3440, height = 1440, touch = false },
}

local STUBS = {
	["src/shared/Assets.luau"] = {
		has = function()
			return false
		end,
	},
	["src/client/factory/Pieces.luau"] = {},
	["src/client/factory/FactoryView.luau"] = {},
}

-- A goal, and a Rush Quest: short, and as long as they get.
local GOALS = {
	{ titleKey = "sell", itemId = "sunstone_bar", progress = 0, goal = 5, number = 1, total = 8 },
	{ titleKey = "have", itemId = "generator", tier = 2, progress = 0, goal = 5, number = 7, total = 8 },
}
local RUSHES = {
	{ item = "sunstone_bar", count = 5, progress = 0, seconds = 60, secondsLeft = 30 },
	{ item = "sunstone_bar", count = 120, progress = 0, seconds = 600, secondsLeft = 599 },
}
-- The most room the guide's line has, and more words than fit it.
local LONGEST = string.rep("Place a Crafter to make Solar Crown ", 3)
-- As long as a tip gets, and what the arrow at the edge of the screen says.
local REBUILD = { floor = 1, price = 1000, changes = 20, left = 0 }
local TIP = "Add a second Crystal Synthesizer"
local LABEL = "Rock this way"
-- The card of the part in hand, with every line, as drawn on each layout: see CardSpot.spec.
local CARD = { regular = { x = 300, y = 236 }, compact = { x = 210, y = 165 } }

local function rect(left: number, top: number, width: number, height: number): Rect
	return { left = left, top = top, right = left + width, bottom = top + height }
end

local function grown(box: Rect, by: number): Rect
	return { left = box.left - by, top = box.top - by, right = box.right + by, bottom = box.bottom + by }
end

-- What is on the screen.
type State = {
	building: boolean,
	long: boolean,
	rush: boolean,
	banner: boolean,
	picked: string?,
	tip: boolean,
	-- By touch, something in hand: the buttons that place, cancel and turn it are out.
	holding: boolean,
	-- The button that builds a floor again, over the build bar.
	rebuild: boolean,
}

local function newStage(screen: Screen): any
	local ui = uikit.new(STUBS)
	local Store, Viewport = ui.load("src/client/state/Store"), ui.load("src/client/ui/Viewport")
	local Vide = ui.load("Packages/Vide")
	local Placed, Lane = ui.load("src/client/ui/hud/Placed"), ui.load("src/client/ui/hud/Lane")
	local Measure, Theme = ui.load("src/client/ui/Measure"), ui.load("src/client/ui/Theme")
	local Rail = ui.load("src/client/ui/hud/Rail")
	local EventChip = ui.load("src/client/ui/hud/EventChip")
	-- Away from their own mine, so that the event's chip has its Home button.
	local isAway = true
	ui.load("src/client/play/Travel").isAway = function()
		return isAway
	end
	Store.event({ kind = "overdrive", secondsLeft = 599 })
	local Anchors, TouchArea = ui.load("src/client/ui/Anchors"), ui.load("src/client/ui/components/TouchArea")
	ui.workspace.CurrentCamera = nil

	local scaling = Scaling.compute(screen.width, screen.height, screen.touch)
	local scale, compact = scaling.scale, scaling.compact
	local width, height = screen.width / scale, screen.height / scale
	Viewport.scale(scale)
	Viewport.compact(compact)
	Viewport.size(roblox.Vector2.new(width, height))
	Viewport.strip({ left = 164 / scale, right = width, height = 58 / scale })
	local jump: Rect? = nil
	if screen.touch then
		-- Roblox's jump button: see HudLayout.spec.
		local isPhone = screen.height < 600
		local size = (if isPhone then 70 else 120) / scale
		local at = rect(width - (if isPhone then 25 else 50) / scale - size, height - 20 / scale - size, size, size)
		jump = at
		Viewport.jumpButton({ left = at.left, top = at.top, width = size, height = size })
	end
	Store.inputMode(if screen.touch then "touch" else "mouse")

	local gui = ui.newInstance("ScreenGui", true)
	gui.Name = "Hud"
	gui.AbsoluteSize = roblox.Vector2.new(screen.width, screen.height)
	local stage: any = { name = `{screen.width} x {screen.height}`, compact = compact }
	Vide.mount(function()
		return {
			ui.load("src/client/ui/hud/Banner")(),
			ui.load("src/client/ui/hud/GuideView")(),
		}
	end, gui)
	local finger, line, banner
	for _, one in ui.inside(gui) do
		if one.Name == "Finger" then
			finger = one
		elseif one.Name == "GuideLine" then
			line = one
		elseif one.Name == "Banner" then
			banner = one
		end
	end
	finger.AbsoluteSize = gui.AbsoluteSize
	local arrow: any = nil
	for _, one in finger:GetChildren() do
		if one.Name ~= "Note" then
			arrow = one
		end
	end

	-- The buttons there are now, by name, and those there have been.
	local buttons: { [string]: Rect } = {}
	local made: { [string]: any } = {}

	local function corner(state: State): { [string]: Rect }
		return HudLayout.cornerButtons({
			compact = compact,
			width = width,
			height = height,
			building = state.building,
			touch = screen.touch,
			jump = jump,
			holding = state.holding,
		})
	end

	local laid: State
	local function lay(state: State): { [string]: Rect }
		local placed, look = Placed.now(), HudLayout.of(compact)
		local found: { [string]: Rect } = { gear = placed.gear }
		found.order = placed.order :: Rect
		if state.rush then
			found.rush = placed.rush :: Rect
		end
		local hammer = HudLayout.hammer(compact, width, height, jump)
		if jump or not state.building then
			found.build = rect(hammer.right - look.hammer, hammer.bottom - look.hammer, look.hammer, look.hammer)
		end
		if not state.building or not (compact or screen.touch) then
			found.gauge = placed.gauge
			for number = 1, HudLayout.LAYERS do
				if not compact then
					found[`floor{number}`] = HudLayout.layerButton(placed.gauge, number)
				elseif Store.layersOpen() then
					local panel = look.layers
					local column, row = (number - 1) % panel.columns, (number - 1) // panel.columns
					found[`floor{number}`] = rect(
						(placed.layers :: Rect).left
							+ panel.pad
							+ panel.rim
							+ panel.gap
							+ column * (panel.width + panel.gap),
						(placed.layers :: Rect).top + panel.pad + row * (panel.height + panel.gap),
						panel.width,
						panel.height
					)
				end
			end
			if compact then
				local gauge = placed.gauge
				found.layers = rect(gauge.left, gauge.top, gauge.right - gauge.left, look.gauge.button)
			end
		end
		if not state.building then
			for index = 1, Rail.count() do
				local column = (index - 1) % look.rail.columns
				local row = (index - 1) // look.rail.columns
				found[`rail{index}`] = rect(
					placed.rail.left + column * (look.rail.width + look.rail.gap),
					placed.rail.top + row * (look.rail.size + look.rail.gap),
					look.rail.width,
					look.rail.size
				)
			end
		else
			local bar, tools = placed.bar :: Rect, placed.tools :: Rect
			for index = 1, HudLayout.SLOTS do
				found[`slot{index}`] = rect(
					bar.left + (index - 1) * (look.bar.slot + look.bar.slotGap),
					bar.bottom - look.bar.slotHeight,
					look.bar.slot,
					look.bar.slotHeight
				)
			end
			local names = { "Move", "Upgrade", "Remove", "Clear", "Rotate", "Undo", "ToggleBuild" }
			for index, name in names do
				if screen.touch and (name == "ToggleBuild" or (name == "Rotate" and state.picked == nil)) then
					continue
				end
				local columns = HudLayout.toolColumns(compact, screen.touch)
				found[if name == "ToggleBuild" then "done" else `tool_{name}`] = rect(
					tools.left + ((index - 1) % columns) * (look.bar.tool + look.bar.toolGap),
					tools.top + look.bar.keyRoom + ((index - 1) // columns) * (look.bar.tool + look.bar.keyRoom),
					look.bar.tool,
					look.bar.tool
				)
			end
			local picker = Placed.picker()
			if picker then
				local plain = PickerLayout.of(compact)
				local inset = plain.pad + PickerLayout.edge(compact)
				for index = 1, if state.picked == "sorter" then plain.sorter else #Visuals.channels do
					found[`choice{index}`] = rect(
						picker.left + inset + (index - 1) * (plain.button + plain.gap),
						picker.top + plain.pad + plain.title + PickerLayout.TITLE_GAP,
						plain.button,
						plain.button
					)
				end
			end
			for name, at in corner(state) do
				if name ~= "hammer" then
					found[string.lower(name)] = at
				end
			end
			found.rebuild = Placed.rebuild() :: Rect
		end
		-- The event's chip along the top, with Home at its end.
		local chip = HudLayout.placeChips(compact, width, placed, {
			{ id = "event", forms = EventChip.forms(look.chip) },
		}).event
		found.event = rect(chip.x, chip.y, chip.width, chip.height)
		found.eventGo = rect(chip.x + chip.width * 0.7, chip.y + 3, chip.width * 0.25, chip.height - 6)
		local now = Lane.current()
		if now.tip and not now.hidden then
			local column = Lane.layout()
			local wide = (Measure.text(TIP, column.tipText) + column.tip * 1.4) * now.scale
			found.tip = rect(now.centre - wide / 2, now.tip, wide, column.tip * now.scale)
		end
		return found
	end

	-- Puts the HUD in a state.
	function stage.set(state: State, anchor: string?)
		laid = state
		Store.buildActive(state.building)
		Store.rebuild(if state.rebuild then REBUILD else nil)
		Store.order(GOALS[if state.long then 2 else 1])
		Store.rush(if state.rush then RUSHES[if state.long then 2 else 1] else nil)
		Store.buildTarget(
			if state.picked
				then { id = 1, typeId = state.picked, tier = 1, refund = 0, config = 0, floor = 1, linked = 0 }
				else nil
		)
		Store.tip(if state.tip then { id = "a", text = TIP } else nil)
		Store.noticeSlot(if state.tip then "tip" else nil)
		Store.guide({ text = LONGEST })
		Store.guideAnchor(anchor)
		Store.banner(if state.banner
			then {
				id = 1,
				title = "Gold Rush",
				text = "Drills get 3x luck for rare finds",
				icon = "coin",
				fill = "gold",
			}
			else nil)
		buttons = lay(state)
		for name, at in buttons do
			if made[name] == nil then
				Vide.mount(function()
					made[name] = ui.load("src/client/ui/New")("TextButton")({
						Name = name,
						-- What has a size is a GuiObject to uikit: without one, a button that isn't there would still count.
						Size = roblox.UDim2.fromOffset(1, 1),
						TouchArea.mark(),
						Anchors.set(name),
					})
					return made[name]
				end, gui)
			end
			made[name].AbsolutePosition = roblox.Vector2.new(at.left * scale, at.top * scale)
			made[name].AbsoluteSize = roblox.Vector2.new((at.right - at.left) * scale, (at.bottom - at.top) * scale)
		end
		for name, one in made do
			one.Visible = buttons[name] ~= nil
		end
		-- Long enough for a line or a banner to have come or gone, and for the guide to have looked again.
		ui.run(0.6)
	end

	-- Points the guide at a button, and says whether the arrow is drawn.
	function stage.point(name: string?): Rect?
		Store.guideAnchor(name)
		ui.run(0.12)
		return stage.arrow()
	end

	-- Where the player is: on a layer of their own mine, or away from it with nil. `isOpen` for a phone's panel of layers.
	function stage.at(floor: number?, isOpen: boolean?)
		isAway = floor == nil
		Store.currentFloor(floor or 1)
		Store.layersOpen(isOpen == true)
	end

	-- Puts the card of the part in hand where build/Inspect does, clear of a ghost in the middle, and gives its place.
	function stage.card(): Rect
		local size = if compact then CARD.compact else CARD.regular
		local extra: { Rect } = {}
		for _, one in { Lane.newCard(Viewport.size(), compact), Placed.rebuild() } :: { Rect? } do
			if one then
				table.insert(extra, one)
			end
		end
		for _, one in corner(laid) do
			table.insert(extra, one)
		end
		local middle = { x = width / 2, y = height * 0.6 }
		local spot = CardSpot.building({
			placed = Placed.now(),
			screen = { x = width, y = height },
			compact = compact,
			laneWidth = Lane.layout().width,
			jump = jump,
			extra = extra,
			picker = Placed.picker(),
			arrow = Placed.arrow,
		}, size, if compact then rect(middle.x - 20, middle.y - 20, 40, 40) else nil)
		local at = rect(spot.left, spot.top, size.x, size.y)
		Placed.card = at
		ui.run(0.12)
		return at
	end
	function stage.noCard()
		Placed.card = nil
	end

	-- The arrow at the edge of the screen for something that way, as the guide places it, and what it says.
	function stage.edge(way: { x: number, y: number }): (Rect?, Rect?)
		local half = (HudLayout.ARROW.long + HudLayout.ARROW.bob) / 2
		local free = Placed.free(12, half)
		local placed = EdgeAim.place(way, free)
		if placed == nil then
			return nil, nil
		end
		local wide, tall = Measure.text(LABEL, 24), 28
		local at = EdgeAim.label(placed, free, wide, tall, 12, Lane.newCard(Viewport.size(), compact))
		return rect(placed.x - half, placed.y - half, 2 * half, 2 * half),
			if at then rect(at.x - wide / 2, at.y - tall / 2, wide, tall) else nil
	end

	-- What the arrow covers, if it is drawn: its middle is half its length from its point, and it bobs.
	function stage.arrow(): Rect?
		if not arrow.Visible then
			return nil
		end
		local at, turn = arrow.Position, arrow.Rotation
		local isUpright = turn % 180 == 0
		local long, wide = 64, 44
		local w, h = if isUpright then wide else long, if isUpright then long else wide
		return rect(at.X.Offset - w / 2, at.Y.Offset - h / 2, w, h)
	end

	-- Whether a button has the guide's glow round it, all of it on the screen.
	function stage.glows(name: string): boolean
		local at = buttons[name]
		for _, one in ui.inside(made[name]) do
			if one.Name == "GuideGlow" then
				for _, layer in one:GetChildren() do
					local x = (at.left + at.right) / 2 + layer.Position.X.Offset
					local y = (at.top + at.bottom) / 2 + layer.Position.Y.Offset
					local w = at.right - at.left + layer.Size.X.Offset
					local h = at.bottom - at.top + layer.Size.Y.Offset
					if x - w / 2 < 0 or y - h / 2 < 0 or x + w / 2 > width or y + h / 2 > height then
						return false
					end
				end
				return true
			end
		end
		return false
	end

	-- Whether the guide's glow in a button is a ring that keeps inside it, with nothing filled in over it.
	function stage.hasRing(name: string): boolean
		local rings = 0
		for _, one in ui.inside(made[name]) do
			if one.Name == "GuideGlow" then
				for _, layer in one:GetChildren() do
					local stroke = layer:FindFirstChildOfClass("UIStroke")
					local isInside = layer.Size.X.Offset <= 0
						and layer.Size.Y.Offset <= 0
						and layer.Position.X.Offset == 0
						and layer.Position.Y.Offset == 0
					if stroke == nil or not isInside or layer.BackgroundTransparency ~= 1 then
						return false
					elseif stroke.BorderStrokePosition ~= (roblox :: any).Enum.BorderStrokePosition.Inner then
						return false
					end
					rings += 1
				end
			end
		end
		return rings > 0
	end

	-- The mark beside the layer the player is on, on a computer.
	function stage.here(): Rect?
		return if compact then nil else HudLayout.here(Placed.now().gauge, Store.currentFloor())
	end

	-- Everything drawn now, by name, with the outline round what comes and goes.
	function stage.drawn(): { [string]: Rect }
		local all: { [string]: Rect } = table.clone(buttons)
		local placed = Placed.now()
		all.cash = placed.cash
		if not compact then
			-- On a phone the bag is in the cash's own space.
			all.bag = placed.bag
		end
		local picker = Placed.picker()
		if picker then
			for index = 1, 9 do
				all[`choice{index}`] = nil :: any
			end
			all.picker = picker
		end
		if banner.Visible then
			local at, size = banner.Position, banner.Size
			all.banner = grown(rect(at.X.Offset, at.Y.Offset, size.X.Offset, size.Y.Offset), Theme.stroke.medium)
		end
		if line.Visible then
			local at = line.Position
			local wide = math.min(Placed.guideWidth(), HudLayout.of(compact).guide.widest)
			all.line = rect(at.X.Offset - wide, at.Y.Offset, wide, line.Size.Y.Offset)
		end
		return all
	end

	return stage
end

-- `longest` for only the longest goals, which the quest cards alone go by.
local function statesOf(longest: boolean): { State }
	local states: { State } = {}
	for _, building in { false, true } do
		for _, picked in (if building then { "none", "sorter", "tube_in" } else { "none" }) :: { string } do
			local mores: { string } = { "", "tip" }
			if building and picked == "none" then
				table.insert(mores, "rebuild")
				table.insert(mores, "tip rebuild")
			end
			for _, long in (if longest then { true } else { false, true }) :: { boolean } do
				for _, rush in { false, true } do
					for _, banner in { false, true } do
						for _, more in mores do
							table.insert(states, {
								rebuild = string.find(more, "rebuild") ~= nil,
								building = building,
								long = long,
								rush = rush,
								banner = banner,
								tip = string.find(more, "tip") ~= nil,
								picked = if picked == "none" then nil else picked,
								holding = building and picked == "none" and more ~= "",
							})
						end
					end
				end
			end
		end
	end
	return states
end

local function describeState(state: State): string
	local words = {}
	for _, name in { "building", "long", "rush", "banner", "tip", "holding", "rebuild" } do
		if (state :: any)[name] then
			table.insert(words, name)
		end
	end
	return `{table.concat(words, ", ")} {state.picked or ""}`
end

-- What the guide points at, on the HUD.
local TARGETS = { "build", "done", "rotate", "eventGo", "tool_Move", "slot1", "slot4", "slot8" }
-- Left, right, up and down to each side: which way something out of view is.
local WAYS = {
	{ x = -1, y = 0 },
	{ x = 1, y = 0 },
	{ x = -0.7, y = 0.7 },
	{ x = 0.7, y = 0.7 },
	{ x = -0.1, y = -1 },
	{ x = 0.1, y = -1 },
}

-- What hangs together on purpose: the guide's line is tucked under the card.
local TOGETHER = { ["line order"] = true, ["event eventGo"] = true }

describe("what comes and goes on the HUD", function()
	for _, screen in SCREENS do
		it(`covers nothing else, at {screen.width} x {screen.height}`, function()
			local stage = newStage(screen)
			local faults: { [string]: string } = {}
			local lines = 0
			for _, state in statesOf(false) do
				stage.set(state, nil)
				local drawn = stage.drawn()
				lines += if drawn.line then 1 else 0
				-- The line is only ever away for a banner.
				expect(drawn.line ~= nil or state.banner).toBe(true)
				expect((drawn.banner ~= nil) == state.banner).toBe(true)
				for _, name in { "banner", "line", "tip", "picker", "order", "rush" } do
					for other, box in drawn do
						local pair = if name < other then `{name} {other}` else `{other} {name}`
						if name ~= other and drawn[name] and not TOGETHER[pair] then
							if HudLayout.overlaps(drawn[name], box) then
								faults[pair] = describeState(state)
							end
						end
					end
				end
			end
			expect(lines > 0).toBe(true)
			expect(faults).toEqual({})
		end)

		it(`and the guide's arrow covers nothing that can be pressed, at {screen.width} x {screen.height}`, function()
			local stage = newStage(screen)
			local faults: { [string]: string } = {}
			local shown: { [string]: number } = {}
			local beside = 0
			for _, state in statesOf(true) do
				stage.noCard()
				stage.set(state, nil)
				local drawn = stage.drawn()
				for _, target in TARGETS do
					if drawn[target] == nil then
						continue
					end
					local arrow = stage.point(target)
					expect(stage.glows(target)).toBe(true)
					if arrow then
						shown[target] = (shown[target] or 0) + 1
						for other, box in drawn do
							-- The cash can't be pressed, and the guide's arrow may go over its own line.
							local isFree = other == "line" or other == "cash" or other == "bag"
							if other ~= target and other ~= "event" and not isFree then
								if HudLayout.overlaps(arrow, box) then
									faults[`{target} {other}`] = describeState(state)
								end
							end
						end
					end
					if state.building and state.picked == nil and string.match(target, "^slot") then
						-- With a part's card up as well: the card moves aside, or else the arrow is away.
						local card = stage.card()
						local now = stage.arrow()
						if now and HudLayout.overlaps(now, card) then
							faults[`{target} card`] = describeState(state)
						end
						beside += if now then 1 else 0
						expect(stage.glows(target)).toBe(true)
						stage.noCard()
					end
				end
			end
			expect(faults).toEqual({})
			-- It is only away where something is in its way.
			for _, target in { "build", "slot1", "slot8" } do
				expect((shown[target] or 0) > 0).toBe(true)
			end
			expect(beside > 0).toBe(true)
		end)

		it(`nor anything at all at a layer's button, at {screen.width} x {screen.height}`, function()
			local stage = newStage(screen)
			local faults: { [string]: string } = {}
			local arrows, rings = 0, 0
			-- On a phone, the button that opens the panel, and then the layers in it.
			for _, isOpen in (if stage.compact then { false, true } else { false }) :: { boolean } do
				for index, state in statesOf(true) do
					-- The layer buttons aren't there in build mode on a phone or by touch: see ButtonNames.spec.
					if (state.building and (stage.compact or screen.touch)) or state.picked == "tube_in" then
						continue
					end
					stage.noCard()
					for layer = 1, HudLayout.LAYERS do
						-- From each of the others in turn, those next to it too.
						local from = (layer + index % (HudLayout.LAYERS - 1)) % HudLayout.LAYERS + 1
						stage.at(from, isOpen)
						if layer == 1 or not isOpen then
							stage.set(state, `floor{layer}`)
						end
						local name = if stage.compact and not isOpen then "layers" else `floor{layer}`
						local arrow = stage.point(`floor{layer}`)
						local drawn = stage.drawn()
						drawn.here = stage.here() :: Rect
						if isOpen then
							drawn.line = nil :: any
						end
						expect(stage.glows(name)).toBe(true)
						expect(stage.hasRing(name)).toBe(true)
						rings += 1
						arrows += if arrow then 1 else 0
						local button = drawn[name]
						local y = (button.top + button.bottom) / 2
						local look = HudLayout.ARROW
						local place = rect(
							button.left - look.gap - look.bob - look.long,
							y - look.wide / 2,
							look.bob + look.long,
							look.wide
						)
						local inTheWay = false
						for other, box in drawn do
							if other == name then
								continue
							end
							inTheWay = inTheWay or HudLayout.overlaps(place, box)
							if arrow and HudLayout.overlaps(arrow, box) then
								faults[`{name} {other}`] = describeState(state)
							end
						end
						-- It is there whenever there is room for it to the button's left.
						if arrow == nil and not inTheWay and not isOpen then
							faults[`{name} has no arrow`] = describeState(state)
						end
					end
				end
			end
			expect(faults).toEqual({})
			expect(rings > 0).toBe(true)
			if not stage.compact then
				expect(arrows > 0).toBe(true)
			end
		end)

		it(`nor do the arrow at the edge and its words, at {screen.width} x {screen.height}`, function()
			local stage = newStage(screen)
			local faults: { [string]: string } = {}
			local arrows, labels = 0, 0
			for _, state in statesOf(true) do
				stage.noCard()
				stage.set(state, nil)
				local drawn = stage.drawn()
				if state.building and state.picked == nil then
					drawn.card = stage.card()
				end
				-- A tip comes and goes over the middle, where the arrow at the edge doesn't reach.
				for _, way in WAYS do
					local arrow, label = stage.edge(way)
					arrows += if arrow then 1 else 0
					labels += if label then 1 else 0
					for other, box in drawn do
						if arrow and other ~= "line" and HudLayout.overlaps(arrow, box) then
							faults[`edge {other}`] = describeState(state)
						end
						if label and HudLayout.overlaps(label, box) then
							faults[`label {other}`] = describeState(state)
						end
					end
				end
			end
			expect(faults).toEqual({})
			expect(arrows > 0 and labels > 0).toBe(true)
		end)
	end
end)
