--!strict
-- Shows a new player what to do next. It only watches and points: nothing here stops them doing something else.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Aim = require(script.Parent.Parent.build.Aim)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Cues = require("../play/Cues")
local Flow = require(script.Parent.Flow)
local Orders = require(script.Parent.Parent.build.Orders)
local Pointer = require(script.Parent.Pointer)
local Preview = require(script.Parent.Parent.build.Preview)
local Prices = require(ReplicatedStorage.Shared.rules.Prices)
local Quote = require(script.Parent.Parent.build.Quote)
local Spotlight = require(script.Parent.Spotlight)
local Steps = require(script.Parent.Steps)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local Wording = require("../ui/Wording")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Guide = {}

local STEP_SECONDS = 0.15
-- How long a player does nothing before they get a hint.
local PATIENCE_SECONDS = 8
-- How long something said in passing stays up.
local ASIDE_SECONDS = 5

-- How often where to point is worked out again.
local LOOK_SECONDS = 0.5

local FLOOR = Steps.LAYER
-- The upgrades to point out, in this order.
local OFFERS = { "pickaxe_power", "core_boost" }

-- The buttons that go in place of {key}.
local ACTIONS: { [string]: string } = {
	mine_ore = "Mine",
	place_drill = "Place",
	draw_belt = "Place",
	leave_build = "ToggleBuild",
	open_build = "ToggleBuild",
	upgrade_drill = "Upgrade",
}

-- What the player has done lately, to tell when they've stopped.
local lastActs = ""
local actedAt = 0
-- Something said in passing: an entry in Strings.tutorial.
local aside: string? = nil
local asideUntil = 0
local lastId: string? = nil

local spotFor: string? = nil
local spotAt = 0
local spot: Pointer.Spot? = nil

-- How things stand ----------------------------------------------------------------------------------------------------

local function offer(): string?
	local levels = Store.upgrades()
	local funds = { cash = Store.cash(), sparks = Store.sparks() }
	for _, id in OFFERS do
		if (levels[id] or 1) == 1 and Upgrades.canBuy(levels, id, funds, { tracks = Store.tracks() } :: any) then
			return id
		end
	end
	return nil
end

local function standing(preview: Preview.Preview, survey: Flow.Survey): Steps.State
	local unlocks = Store.unlocks()
	local owned = preview:owned()
	local cash = Store.cash() - Orders.owed()
	local order = Store.order()
	local backpack = Store.backpack()
	local plotIndex, floor = Aim.standing()

	local canUpgradeDrill = false
	if (Store.tiers().drill or 1) >= 2 then
		for _, drill in survey.drills do
			if drill.tier == 1 and Prices.upgrade("drill", FLOOR, 2) <= cash then
				canUpgradeDrill = true
			end
		end
	end
	return {
		layer = Store.deepestFloor(),
		quest = Store.quest(),
		left = if order then math.max(order.goal - order.progress, 0) else 0,
		bag = backpack.count,
		bagSize = backpack.capacity,
		cash = cash,
		drillPrice = if unlocks.drill and #Flow.freeNodes(preview, FLOOR) > 0
			then Quote.place("drill", FLOOR, owned)
			else nil,
		forgePrice = if unlocks.forge then Quote.place("forge", FLOOR, owned) else nil,
		isHome = plotIndex ~= nil and floor == FLOOR,
		isBuilding = Store.buildActive(),
		part = Store.buildPart(),
		screen = Store.screen(),
		drills = #survey.drills,
		ore = survey.ore,
		bars = survey.bars,
		loose = survey.loose,
		raw = survey.raw,
		offer = offer(),
		canUpgradeDrill = canUpgradeDrill,
	}
end

-- Notes when the player last did something.
local function watch(state: Steps.State, now: number)
	local acts = `{Orders.version} {state.bag} {state.quest} {state.isBuilding} {state.part} {state.screen}`
	for _, id in OFFERS do
		acts ..= ` {Store.upgrades()[id]}`
	end
	if acts ~= lastActs then
		lastActs = acts
		actedAt = now
	end
end

-- Where to point ------------------------------------------------------------------------------------------------------

-- The node to mine: the first one, until there's a drill on it.
local function oreSpot(plotIndex: number, preview: Preview.Preview): Pointer.Spot?
	local node = Content.floors[FLOOR].nodes[1]
	local at: Flow.Cell = Flow.freeNodes(preview, FLOOR)[1] or node
	if Store.quest() == 1 then
		at = node
	end
	local size = Content.nodeSize
	return Pointer.cells(plotIndex, FLOOR, at.x, at.z, size, size)
end

local function spotOf(
	target: Steps.Target,
	plotIndex: number,
	preview: Preview.Preview,
	survey: Flow.Survey
): Pointer.Spot?
	if target == "ore" then
		return oreSpot(plotIndex, preview)
	elseif target == "core" then
		local core = Content.core
		local found = Pointer.cells(plotIndex, FLOOR, core.x, core.z, core.width, core.depth)
		found.height = 9
		return found
	elseif target == "drillSpot" then
		local node = Flow.freeNodes(preview, FLOOR)[1]
		return if node then Pointer.cells(plotIndex, FLOOR, node.x, node.z, 2, 2) else nil
	elseif target == "forgeSpot" then
		local at = Flow.forgeSpot(preview, FLOOR)
		return if at then Pointer.cells(plotIndex, FLOOR, at.x, at.z, 2, 2) else nil
	elseif target == "beltPath" then
		local path = Flow.path(preview, FLOOR, survey)
		if path == nil then
			return nil
		end
		local found = Pointer.cells(plotIndex, FLOOR, path[1].x, path[1].z, 1, 1)
		found.height = 2
		local points = {}
		for _, cell in path do
			table.insert(points, WorldConfig.cellToWorld(plotIndex, FLOOR, cell.x, cell.z).Position)
		end
		found.path = points
		return found
	end
	for _, drill in survey.drills do
		if drill.tier == 1 then
			local found = Pointer.cells(plotIndex, FLOOR, drill.x, drill.z, 2, 2)
			found.height = 7
			return found
		end
	end
	return nil
end

-- The part of the HUD that gets a building in hand.
local function anchorOf(part: string): string
	if Store.buildActive() then
		for index, slot in Store.hotbar() do
			if slot.buildingId == part then
				return `slot{index}`
			end
		end
	end
	return "build"
end

local function lineFor(id: string, action: string?, part: string?): Store.Guide?
	local line = Strings.tutorial[id]
	if line == nil then
		return nil
	end
	local mode = Store.inputMode()
	local text = (if mode == "touch" then line.touch elseif mode == "gamepad" then line.gamepad else line.keyboard)
		or line.prompt
	if part then
		text = Text.fill(text, { part = Wording.building(part) })
	end
	return { text = text, action = action }
end

local function slotAction(part: string): string
	if Store.inputMode() == "gamepad" then
		return if Store.buildActive() then "NextSlot" else "ToggleBuild"
	end
	for index, slot in Store.hotbar() do
		if slot.buildingId == part then
			return `Slot{index}`
		end
	end
	return "ToggleBuild"
end

-- Showing it ----------------------------------------------------------------------------------------------------------

local function nothing()
	Pointer.show(nil)
	Store.setGuide(nil, nil)
end

-- With nothing to teach, there may still be something new to point at.
local function showSpotlight()
	Pointer.show(nil)
	local anchor, part = Spotlight.current()
	if part then
		anchor = if Store.buildPart() == part then nil else anchorOf(part)
	elseif anchor == "menu" and Store.screen() == "shop" then
		Spotlight.stop()
		anchor = nil
	end
	local said = aside
	Store.setGuide(if said and os.clock() < asideUntil then lineFor(said) else nil, anchor)
end

local function show(step: Steps.Step, plotIndex: number, preview: Preview.Preview, survey: Flow.Survey)
	local id = step.id
	if id == "open_shop" and step.anchor ~= "menu" then
		id = "buy_upgrade"
	end
	if step.pick then
		local line = if Store.buildActive() then "pick_part_building" else "pick_part"
		-- Pressing the key gets it in hand at once. Anyone else has to find the button.
		Store.setGuide(lineFor(line, slotAction(step.pick), step.pick), anchorOf(step.pick))
	else
		local anchor = step.anchor
		if anchor == "done" and Store.inputMode() == "touch" then
			anchor = "build"
		end
		Store.setGuide(lineFor(id, ACTIONS[id]), anchor)
	end
	if step.target and step.pick == nil and Store.screen() == nil then
		local key = `{step.target} {Orders.version} {#survey.drills} {#survey.forges}`
		if key ~= spotFor or os.clock() - spotAt > LOOK_SECONDS then
			spotFor, spotAt = key, os.clock()
			spot = spotOf(step.target, plotIndex, preview, survey)
		end
		Pointer.show(spot)
	else
		Pointer.show(nil)
	end

	local name = `{step.id} {step.pick}`
	if name ~= lastId then
		lastId = name
		Cues.play("Step")
	end
end

local function refresh()
	local now = os.clock()
	local plotIndex = workspace:GetAttribute("UiDemo") == nil and Players.LocalPlayer:GetAttribute("PlotIndex")
	if Store.cinematic() or Store.quest() == 0 or type(plotIndex) ~= "number" then
		nothing()
		return
	end
	local screen = Store.screen()
	if Store.deepestFloor() ~= Steps.LAYER then
		showSpotlight()
		return
	end
	local preview = Orders.preview()
	if preview == nil then
		nothing()
		return
	end
	local survey = Flow.survey(preview, FLOOR)
	local state = standing(preview, survey)
	watch(state, now)
	local step = Steps.next(state)
	local isLate = step ~= nil and step.patient and now - actedAt < PATIENCE_SECONDS
	if step == nil or isLate or (aside and now < asideUntil and step.patient) then
		lastId = nil
		showSpotlight()
	elseif screen ~= nil and screen ~= "shop" and screen ~= "build" then
		nothing()
	else
		show(step, plotIndex, preview, survey)
	end
end

-- Says something in passing.
local function say(id: string)
	aside, asideUntil = id, os.clock() + ASIDE_SECONDS
end

function Guide.start()
	Pointer.start()
	Cues.played:Connect(function(name: string)
		if name == "Variant" and Store.deepestFloor() == Steps.LAYER then
			say("first_shiny")
		end
	end)
	task.spawn(function()
		while true do
			refresh()
			task.wait(STEP_SECONDS)
		end
	end)
end

return Guide
