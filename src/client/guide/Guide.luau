--!strict
-- Shows a new player what to do next. It only watches and points: nothing here stops them doing something else.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Aim = require(script.Parent.Parent.build.Aim)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Cues = require("../play/Cues")
local FloorProps = require(script.Parent.Parent.factory.FloorProps)
local Flow = require(script.Parent.Flow)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Leads = require(script.Parent.Leads)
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
local Trace = require(script.Parent.Trace)
local Travel = require(script.Parent.Parent.play.Travel)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local Wording = require("../ui/Wording")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Guide = {}

local STEP_SECONDS = 0.15
-- How long a player does nothing before they get a hint.
local PATIENCE_SECONDS = 8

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
	leave_build_geode = "ToggleBuild",
	shop_from_build = "ToggleBuild",
	open_build = "ToggleBuild",
	upgrade_part = "Upgrade",
}

-- How long a press on the quest card keeps pointing at what's holding the quest up.
local TRACK_SECONDS = 8
-- The tag a gem quest asks for.
local GEM_TAG = "gem"
-- The server event that is up on the Top Rim.
local RIM_EVENT = "giantGeode"

-- What the player has done lately, to tell when they've stopped.
local lastActs = ""
local actedAt = 0
local lastId: string? = nil

-- What in the world the guide's step points at, if it does.
local pointingFor: Steps.Target? = nil

local spotFor: string? = nil
local spotAt = 0
local spot: Pointer.Spot? = nil

-- Until when a press on the quest card is pointing at what's holding it up.
local trackUntil = 0
-- A break that a press on the stuck-line chip asked to see, and until when.
local askedBreak: { plotIndex: number, floor: number, x: number, z: number }? = nil
local breakUntil = 0

-- How things stand ----------------------------------------------------------------------------------------------------

-- The buildings a quest can let go up a Mk, in the order to point them out.
local UPGRADES = { "drill", "forge" }

-- The ones of a kind that are still Mk 1.
local function mkOnes(survey: Flow.Survey, kind: string): { Preview.Building }
	local found: { Preview.Building } = {}
	local all = survey.drills
	if kind == "forge" then
		all = survey.forges
	end
	for _, building in all do
		if building.tier == 1 then
			table.insert(found, building)
		end
	end
	return found
end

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

	local upgrade = nil
	for _, kind in UPGRADES do
		if (Store.tiers()[kind] or 1) >= 2 and #mkOnes(survey, kind) > 0 and Prices.upgrade(kind, FLOOR, 2) <= cash then
			upgrade = kind
			break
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
		upgrade = upgrade,
		rimEvent = Guide.isRimEvent(),
		onRim = Travel.onRim(),
		claimable = order ~= nil and order.claimable == true,
	}
end

-- Whether the Giant Geode is up on the Top Rim, where everyone is meant to go.
function Guide.isRimEvent(): boolean
	local event = Store.event()
	return event ~= nil and event.kind == RIM_EVENT
end

-- Gems ----------------------------------------------------------------------------------------------------------------

local function isGemQuest(): boolean
	local order = Store.order()
	return order ~= nil and not order.ready and order.titleKey == "sellTag" and order.itemId == GEM_TAG
end

local function isGeodeNode(floor: number, x: number, z: number): boolean
	local def = Content.floors[floor]
	for _, node in (if def then def.nodes else {}) :: { any } do
		if node.item == "geode" and node.x == x and node.z == z then
			return true
		end
	end
	return false
end

-- The nearest layer, from `floor`, with Geode rocks, that is open.
local function geodeLayer(floor: number): number?
	local best: number? = nil
	for layer = 1, Store.deepestFloor() do
		local def = Content.floors[layer]
		local has = false
		for _, node in (if def then def.nodes else {}) :: { any } do
			has = has or node.item == "geode"
		end
		if has and (best == nil or math.abs(layer - floor) < math.abs(best - floor)) then
			best = layer
		end
	end
	return best
end

-- How a floor's Geode rocks are joined up, and the Crackers on it.
type GeodeSurvey = {
	crackers: { Preview.Building },
	drills: { Preview.Building },
	line: Leads.GeodeLine,
	-- Where the first line that gets nowhere stops.
	broken: Trace.Break?,
}

local function geodeSurvey(preview: Preview.Preview, floor: number): GeodeSurvey
	local survey: GeodeSurvey = { crackers = {}, drills = {}, line = "none", broken = nil }
	preview:each(function(building)
		if building.floor ~= floor then
			return
		elseif building.typeId == "cracker" then
			table.insert(survey.crackers, building)
		elseif Kinds.of[building.typeId] == "drill" and isGeodeNode(floor, building.x, building.z) then
			table.insert(survey.drills, building)
		end
	end)
	for _, drill in survey.drills do
		local line = Trace.follow(preview, drill)
		local isCracked = false
		for _, cracker in survey.crackers do
			isCracked = isCracked or line.reached[cracker] == true
		end
		if isCracked and line.sold then
			survey.line = "whole"
		elseif survey.line == "none" then
			survey.line = "broken"
			survey.broken = line.broken
		end
	end
	return survey
end

local function gemState(floor: number, survey: GeodeSurvey): Leads.GemState
	local order = Store.order()
	local backpack = Store.backpack()
	return {
		isBuilding = Store.buildActive(),
		hasGeodes = geodeLayer(floor) == floor,
		geodeLayer = geodeLayer(floor),
		crackers = #survey.crackers,
		geodeDrills = #survey.drills,
		line = survey.line,
		gems = Store.bagGems(),
		left = if order then math.max(order.goal - order.progress, 0) else 0,
		bagFull = backpack.count >= backpack.capacity,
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

local function rootPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	return if root then root.Position else nil
end

-- The node nearest the player out of some, or the first with nobody about.
local function nearestOf(plotIndex: number, floor: number, nodes: { Flow.Cell }): Flow.Cell?
	local at = nodes[1]
	local from = rootPosition()
	if from == nil then
		return at
	end
	local nearest = math.huge
	for _, node in nodes do
		local middle = WorldConfig.cellToWorld(plotIndex, floor, node.x, node.z).Position
		local distance = (middle - from).Magnitude
		if distance < nearest then
			at, nearest = node, distance
		end
	end
	return at
end

-- Whether a point in the world is on the screen.
local function inView(position: Vector3): boolean
	local camera = workspace.CurrentCamera
	if camera == nil then
		return false
	end
	local _, visible = camera:WorldToViewportPoint(position)
	return visible
end

-- A free ore node for a Drill on a floor: the nearest of those in view, or else the nearest of all, which may well be
-- behind the player. The arrow at the edge of the screen says it's a rock while it's out of view.
local function freeRock(plotIndex: number, floor: number, preview: Preview.Preview): Pointer.Spot?
	local free = Flow.freeNodes(preview, floor)
	local seen: { Flow.Cell } = {}
	for _, node in free do
		local middle = WorldConfig.cellToWorld(plotIndex, floor, node.x + 0.5, node.z + 0.5).Position
		if inView(middle) then
			table.insert(seen, node)
		end
	end
	local at = nearestOf(plotIndex, floor, if #seen > 0 then seen else free)
	if at == nil then
		return nil
	end
	local size = Content.nodeSize
	local found = Pointer.cells(plotIndex, floor, at.x, at.z, size, size)
	found.label = Strings.hud.rockThisWay
	return found
end

-- The node to mine: the first one to begin with, as it's by the Core, and then whichever is nearest.
local function oreSpot(plotIndex: number, preview: Preview.Preview): Pointer.Spot?
	local at: Flow.Cell = Content.floors[FLOOR].nodes[1]
	local size = Content.nodeSize
	if Store.quest() > 1 or Store.backpack().count > 0 then
		at = nearestOf(plotIndex, FLOOR, Flow.freeNodes(preview, FLOOR)) or at
	end
	return Pointer.cells(plotIndex, FLOOR, at.x, at.z, size, size)
end

-- The nearest Geode rock: any to mine by hand, or a free one for a Drill.
local function geodeSpot(plotIndex: number, floor: number, preview: Preview.Preview, free: boolean): Pointer.Spot?
	local nodes: { Flow.Cell } = {}
	local def = Content.floors[floor]
	for _, node in (if def then def.nodes else {}) :: { any } do
		if node.item == "geode" and (not free or preview:at(floor, node.x, node.z) == nil) then
			table.insert(nodes, { x = node.x, z = node.z })
		end
	end
	local at = nearestOf(plotIndex, floor, nodes)
	if at == nil then
		return nil
	end
	local size = Content.nodeSize
	return Pointer.cells(plotIndex, floor, at.x, at.z, size, size)
end

-- A cell on a floor that a line stops at.
local function brokenSpot(plotIndex: number, broken: Trace.Break): Pointer.Spot
	local found = Pointer.cells(plotIndex, broken.floor, broken.x, broken.z, 1, 1)
	found.height = 2
	return found
end

local function spotOf(
	target: Steps.Target,
	plotIndex: number,
	floor: number,
	preview: Preview.Preview,
	survey: Flow.Survey?,
	part: string?
): Pointer.Spot?
	if target == "ore" then
		return oreSpot(plotIndex, preview)
	elseif target == "core" then
		local core = Content.core
		local found = Pointer.cells(plotIndex, floor, core.x, core.z, core.width, core.depth)
		found.height = 9
		return found
	elseif target == "geode" or target == "geodeSpot" then
		return geodeSpot(plotIndex, floor, preview, target == "geodeSpot")
	elseif target == "cracker" then
		local geodes = geodeSurvey(preview, floor)
		if geodes.broken then
			return brokenSpot(plotIndex, geodes.broken)
		end
		local cracker = geodes.crackers[1]
		if cracker == nil then
			return nil
		end
		local found = Pointer.cells(plotIndex, floor, cracker.x, cracker.z, 2, 2)
		found.height = 7
		return found
	elseif survey == nil then
		return nil
	elseif target == "drillSpot" then
		return freeRock(plotIndex, FLOOR, preview)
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
	local building = mkOnes(survey, part or "drill")[1]
	if building == nil then
		return nil
	end
	local found = Pointer.cells(plotIndex, FLOOR, building.x, building.z, 2, 2)
	found.height = 7
	return found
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

local function lineFor(id: string, action: string?, part: string?, values: { [string]: string | number }?): Store.Guide?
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
	if values then
		text = Text.fill(text, values)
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
	pointingFor = nil
	Pointer.show(nil)
	Store.setGuide(nil, nil)
end

-- With a Drill in hand: a free ore node for it (see freeRock). Nil otherwise.
local function nodeSpot(): Pointer.Spot?
	local part = Store.buildPart()
	if not Store.buildActive() or part == nil or Kinds.of[part] ~= "drill" then
		return nil
	end
	local plotIndex, floor = Aim.standing()
	local preview = Orders.preview()
	if plotIndex == nil or floor == nil or preview == nil then
		return nil
	end
	return freeRock(plotIndex, floor, preview)
end

-- With nothing to teach, there may still be something new to point at.
local function showSpotlight()
	pointingFor = nil
	Pointer.show(nodeSpot())
	local anchor, part = Spotlight.current()
	if part then
		anchor = if Store.buildPart() == part then nil else anchorOf(part)
	elseif anchor == "menu" and Store.screen() == "shop" then
		Spotlight.stop()
		anchor = nil
	end
	Store.setGuide(nil, anchor)
end

local function show(
	step: Steps.Step,
	plotIndex: number,
	floor: number,
	preview: Preview.Preview,
	survey: Flow.Survey?,
	values: { [string]: string | number }?
)
	local id = step.id
	if id == "open_shop" and step.anchor ~= "menu" then
		id = "buy_upgrade"
	end
	if step.pick then
		local isBuilding = Store.buildActive()
		local line = if isBuilding then "pick_part_building" else "pick_part"
		-- Pressing the key gets it in hand at once. Anyone else has to find the button. With a keyboard the words say
		-- which key, so nothing points at the Build button, which would be another key.
		local anchor: string? = anchorOf(step.pick)
		if not isBuilding and Store.inputMode() == "mouse" then
			anchor = nil
		end
		Store.setGuide(lineFor(line, slotAction(step.pick), step.pick), anchor)
	else
		local anchor = step.anchor
		if anchor == "done" and Store.inputMode() == "touch" then
			anchor = "build"
		end
		Store.setGuide(lineFor(id, ACTIONS[id], step.part, values), anchor)
	end
	pointingFor = if step.pick == nil then step.target else nil
	if step.target and step.pick == nil and Store.screen() == nil then
		local drills = if survey then #survey.drills else 0
		local forges = if survey then #survey.forges else 0
		local key = `{step.target} {step.part} {floor} {Orders.version} {drills} {forges}`
		if key ~= spotFor or os.clock() - spotAt > LOOK_SECONDS then
			spotFor, spotAt = key, os.clock()
			spot = spotOf(step.target, plotIndex, floor, preview, survey, step.part)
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

local function isScreenInTheWay(): boolean
	local screen = Store.screen()
	return screen ~= nil and screen ~= "shop" and screen ~= "build"
end

-- Leads a gem quest: to a Geode rock, and then to a line through a Geode Cracker. Returns whether it showed anything.
local function showGems(plotIndex: number, preview: Preview.Preview, isTracking: boolean): boolean
	local _, floor = Aim.standing()
	if floor == nil then
		return false
	end
	local survey = geodeSurvey(preview, floor)
	local state = gemState(floor, survey)
	local step = Leads.gem(state)
	if step == nil and isTracking and #survey.crackers > 0 then
		-- Gems are on their way: show where they come from.
		step = { id = "gems_coming", target = "cracker", pick = nil, part = nil, anchor = nil, patient = false }
	end
	if step == nil then
		return false
	elseif isScreenInTheWay() then
		nothing()
		return true
	end
	local values: { [string]: string | number } = { layer = state.geodeLayer or 2 }
	show(step, plotIndex, floor, preview, nil, values)
	return true
end

-- What a press on the quest card points at when the guide has nothing else: the first place on this floor where a line
-- stops. Returns whether there was one.
local function showBottleneck(plotIndex: number, preview: Preview.Preview): boolean
	local _, floor = Aim.standing()
	if floor == nil then
		return false
	end
	local found: Trace.Break? = nil
	preview:each(function(building)
		local kind = Kinds.of[building.typeId]
		if found or building.floor ~= floor or (kind ~= "drill" and kind ~= "machine") then
			return
		end
		local line = Trace.follow(preview, building)
		if not line.sold and line.broken then
			found = line.broken
		end
	end)
	if found == nil then
		return false
	end
	local broken = found :: Trace.Break
	pointingFor = nil
	Store.setGuide(lineFor("track_broken", nil, nil), nil)
	Pointer.show(brokenSpot(plotIndex, broken))
	if lastId ~= "track_broken" then
		lastId = "track_broken"
		Cues.play("Step")
	end
	return true
end

local function refresh()
	local now = os.clock()
	local plotIndex = workspace:GetAttribute("UiDemo") == nil and Players.LocalPlayer:GetAttribute("PlotIndex")
	local isGems = isGemQuest()
	FloorProps.setTreasure(isGems)
	if Store.cinematic() or Store.quest() == 0 or type(plotIndex) ~= "number" then
		nothing()
		return
	end
	local asked = askedBreak
	if asked and now < breakUntil and asked.plotIndex == plotIndex then
		Store.setGuide(lineFor("track_broken", nil, nil), nil)
		Pointer.show(brokenSpot(plotIndex, asked :: any))
		if lastId ~= "track_broken" then
			lastId = "track_broken"
			Cues.play("Step")
		end
		return
	end
	local isTracking = now < trackUntil
	local preview = Orders.preview()
	-- A gem quest, on any layer. Something new to point out comes first, for its few seconds.
	local litAnchor, litPart = Spotlight.current()
	local spotlit = litAnchor ~= nil or litPart ~= nil
	if preview and isGems and (isTracking or not spotlit) and showGems(plotIndex, preview, isTracking) then
		return
	end
	if Store.deepestFloor() ~= Steps.LAYER then
		if isTracking and preview and showBottleneck(plotIndex, preview) then
			return
		end
		lastId = nil
		showSpotlight()
		return
	end
	if preview == nil then
		nothing()
		return
	end
	local survey = Flow.survey(preview, FLOOR)
	local state = standing(preview, survey)
	watch(state, now)
	local step = Steps.next(state)
	local isLate = step ~= nil and step.patient and now - actedAt < PATIENCE_SECONDS and not isTracking
	if step == nil or isLate then
		if isTracking and showBottleneck(plotIndex, preview) then
			return
		end
		lastId = nil
		showSpotlight()
	elseif isScreenInTheWay() then
		nothing()
	else
		show(step, plotIndex, FLOOR, preview, survey)
	end
end

-- With a Drill in hand and no free rock in view, the way to one comes first: the arrow at the edge of the screen points
-- there, saying so, instead of at a button for something else, such as the Shop.
local function update()
	refresh()
	if Store.cinematic() or (askedBreak and os.clock() < breakUntil) then
		return
	end
	local rock = nodeSpot()
	local rockInView = rock ~= nil and inView(rock.frame.Position)
	if Steps.rockFirst(rock ~= nil, rockInView, pointingFor) then
		pointingFor = nil
		Store.setGuide(nil, nil)
		Pointer.show(rock)
	end
end

-- Points at whatever is holding up the quest for a few seconds: what a press on the quest card does.
function Guide.track()
	trackUntil = os.clock() + TRACK_SECONDS
	Spotlight.stop()
	update()
end

-- Points at where a line breaks for a few seconds, wherever it is: what a press on the stuck-line chip does.
function Guide.showBreak(plotIndex: number, floor: number, x: number, z: number)
	askedBreak = { plotIndex = plotIndex, floor = floor, x = x, z = z }
	breakUntil = os.clock() + TRACK_SECONDS
	Spotlight.stop()
	update()
end

-- Stops pointing at a break that showBreak pointed at: it has been mended.
function Guide.endBreak()
	if askedBreak then
		askedBreak = nil
		breakUntil = 0
		update()
	end
end

function Guide.start()
	Pointer.start()
	task.spawn(function()
		while true do
			update()
			task.wait(STEP_SECONDS)
		end
	end)
end

return Guide
