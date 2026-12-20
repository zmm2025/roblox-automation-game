--!strict
-- Shows a new player what to do next. It only watches and points: nothing here stops them doing something else.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Aim = require(script.Parent.Parent.build.Aim)
local Bottleneck = require(script.Parent.Bottleneck)
local BuildMode = require(script.Parent.Parent.build.BuildMode)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Cues = require("../play/Cues")
local Feeds = require(script.Parent.Parent.build.Feeds)
local FloorProps = require(script.Parent.Parent.factory.FloorProps)
local Flow = require(script.Parent.Flow)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Leads = require(script.Parent.Leads)
local Machines = require(script.Parent.Parent.factory.Machines)
local Orders = require(script.Parent.Parent.build.Orders)
local Pace = require(script.Parent.Pace)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Pointer = require(script.Parent.Pointer)
local Ports = require(script.Parent.Parent.build.Ports)
local Preview = require(script.Parent.Parent.build.Preview)
local Prices = require(ReplicatedStorage.Shared.rules.Prices)
local Quote = require(script.Parent.Parent.build.Quote)
local Reveals = require("../play/Reveals")
local Spotlight = require(script.Parent.Spotlight)
local Steps = require(script.Parent.Steps)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Tips = require("../state/Tips")
local Trace = require(script.Parent.Trace)
local Travel = require(script.Parent.Parent.play.Travel)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local Veins = require("../play/Veins")
local Wording = require("../ui/Wording")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Guide = {}

-- What goes in place of the {names} in what the guide says.
type Values = { [string]: string | number }

local STEP_SECONDS = 0.15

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
	upgrade_part = "Upgrade",
}

-- How long a press on the quest card keeps pointing at what's holding the quest up.
local TRACK_SECONDS = 8
-- The tag a gem quest asks for.
local GEM_TAG = "gem"
-- The server event that is up on the Top Rim.
local RIM_EVENT = "giantGeode"

-- When to say what Steps and Leads want said.
local pace = Pace.new()
local lastId: string? = nil

-- How long a quest has to have been going before the guide judges how fast it's going.
local RATE_SECONDS = 20
-- How long the arrow stays on the first Sparkling item.
local FIND_SECONDS = 6
-- How long the layer numbers are pointed at, and how long the guide has had nothing to say before they are.
local TRAVEL_SECONDS = 8
local TRAVEL_IDLE_SECONDS = 3
-- An upgrade a quest has just put on sale stays pointed at this long, and for as long as the Shop is open for it.
local UPGRADE_SECONDS = 10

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

-- Whether an upgrade can be bought now.
local function canBuy(id: string): boolean
	local funds = { cash = Store.cash(), sparks = Store.sparks() }
	return Upgrades.canBuy(Store.upgrades(), id, funds, { tracks = Store.tracks() } :: any)
end

local function offer(): string?
	local levels = Store.upgrades()
	for _, id in OFFERS do
		if (levels[id] or 1) == 1 and canBuy(id) then
			return id
		end
	end
	return nil
end

-- How fast the quest is going: about how many seconds it has left, measured from when it began. Nil until it has been
-- going a while.
local rateFor: string? = nil
local rateFrom, rateAt = 0, 0
local function questSeconds(now: number): number?
	local order = Store.order()
	if order == nil then
		return nil
	end
	local key = `{Store.deepestFloor()} {Store.quest()} {order.part}`
	if key ~= rateFor or order.progress < rateFrom then
		rateFor, rateFrom, rateAt = key, order.progress, now
		return nil
	end
	local span = now - rateAt
	if span < RATE_SECONDS then
		return nil
	end
	local rate = (order.progress - rateFrom) / span
	local left = math.max(order.goal - order.progress, 0)
	return if rate > 0 then left / rate else math.huge
end

-- Places worked out from the buildings, which only change when something is built: so worked out again only then.
local places: { [string]: any } = {}
local placesFor: string? = nil
local placesSeen = ""
local placesSeenAt = -math.huge

-- What is built, in short: changes when anything is built, removed, moved or upgraded, by the player or not (a floor
-- built again from its blueprint). Worked out at most twice a second.
local function builtKey(preview: Preview.Preview): string
	local now = os.clock()
	if now - placesSeenAt < LOOK_SECONDS then
		return `{Orders.version} {placesSeen}`
	end
	local count, sum = 0, 0
	preview:each(function(building)
		count += 1
		sum += building.id * 7 + building.x * 31 + building.z * 17 + building.rot + building.tier * 3
	end)
	placesSeen, placesSeenAt = `{count} {sum}`, now
	return `{Orders.version} {placesSeen}`
end

local function place<T>(preview: Preview.Preview, name: string, find: () -> T): T
	local key = builtKey(preview)
	if key ~= placesFor then
		placesFor, places = key, {}
	end
	if places[name] == nil then
		local found = find()
		places[name] = if found == nil then false else { found }
	end
	local found = places[name]
	return if found then found[1] else nil :: any
end

local function forgeAt(preview: Preview.Preview): Flow.Cell?
	return place(preview, "forge", function()
		return Flow.forgeSpot(preview, FLOOR)
	end)
end

local function beltPathOf(preview: Preview.Preview, survey: Flow.Survey): { Flow.Cell }?
	return place(preview, "belt", function()
		return Flow.path(preview, FLOOR, survey)
	end)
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
	local forgePrice = if unlocks.forge then Quote.place("forge", FLOOR, owned) else nil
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
		forgePrice = forgePrice,
		forgeSpot = forgePrice ~= nil and forgeAt(preview) ~= nil,
		beltPath = survey.loose > 0 and beltPathOf(preview, survey) ~= nil,
		questSeconds = questSeconds(os.clock()),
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
	floor: number,
	crackers: { Preview.Building },
	drills: { Preview.Building },
	-- The Crackers that Geodes get to.
	fed: { Preview.Building },
	line: Leads.GeodeLine,
	-- Where the first line that gets nowhere stops.
	broken: Trace.Break?,
	-- Geode rocks with nothing on them.
	free: number,
}

local RANK: { [Leads.GeodeLine]: number } = { none = 0, broken = 1, cracked = 2, whole = 3 }

local function geodeSurvey(preview: Preview.Preview, floor: number): GeodeSurvey
	local survey: GeodeSurvey =
		{ floor = floor, crackers = {}, drills = {}, fed = {}, line = "none", broken = nil, free = 0 }
	preview:each(function(building)
		if building.floor ~= floor then
			return
		elseif building.typeId == "cracker" then
			table.insert(survey.crackers, building)
		elseif Kinds.of[building.typeId] == "drill" and isGeodeNode(floor, building.x, building.z) then
			table.insert(survey.drills, building)
		end
	end)
	local def = Content.floors[floor]
	for _, node in (if def then def.nodes else {}) :: { any } do
		if node.item == "geode" and preview:at(floor, node.x, node.z) == nil then
			survey.free += 1
		end
	end
	local fed: { [Preview.Building]: boolean } = {}
	for _, drill in survey.drills do
		local line = Trace.follow(preview, drill)
		local isCracked = false
		for _, cracker in survey.crackers do
			if line.reached[cracker] then
				isCracked = true
				if not fed[cracker] then
					fed[cracker] = true
					table.insert(survey.fed, cracker)
				end
			end
		end
		local made: Leads.GeodeLine = if isCracked and line.sold
			then "whole"
			elseif isCracked then "cracked"
			else "broken"
		if RANK[made] > RANK[survey.line] then
			survey.line = made
			survey.broken = line.broken
		end
	end
	return survey
end

-- Where a Geode Cracker would go on a floor's Geode line, and the way for a belt from a Cracker to the Core.
local function crackerAt(preview: Preview.Preview, survey: GeodeSurvey): Flow.Cell?
	return place(preview, `cracker {survey.floor}`, function()
		local ids = {}
		for _, drill in survey.drills do
			table.insert(ids, drill.id)
		end
		return Flow.crackerSpot(preview, survey.floor, ids)
	end)
end

local function crackerPathOf(preview: Preview.Preview, survey: GeodeSurvey): { Flow.Cell }?
	return place(preview, `crackerPath {survey.floor}`, function()
		local gaps = {}
		for _, cracker in survey.fed do
			for _, gap in Flow.gapsOf(preview, cracker) do
				table.insert(gaps, gap)
			end
		end
		return Flow.pathFrom(preview, survey.floor, gaps :: any)
	end)
end

-- Whether they have cracked a Geode by hand since the gem quest began: the gems in the backpack went up.
local crackedFor: string? = nil
local crackedGems = 0
local hasCracked = false
local function crackedByHand(): boolean
	local order = Store.order()
	local key = `{Store.deepestFloor()} {Store.quest()} {order and order.part}`
	local gems = Store.bagGems()
	if key ~= crackedFor then
		crackedFor, crackedGems, hasCracked = key, gems, false
	elseif gems > crackedGems then
		hasCracked = true
	end
	crackedGems = gems
	return hasCracked
end

local function gemState(preview: Preview.Preview, here: number, survey: GeodeSurvey): Leads.GemState
	local order = Store.order()
	local backpack = Store.backpack()
	local owned = preview:owned()
	local layer = geodeLayer(here)
	local isHere = layer == here
	local crackerOpen = Store.unlocks().cracker == true
	return {
		isBuilding = Store.buildActive(),
		hasGeodes = isHere,
		geodeLayer = layer,
		crackerOpen = crackerOpen,
		crackers = #survey.crackers,
		geodeDrills = #survey.drills,
		line = survey.line,
		cash = Store.cash() - Orders.owed(),
		drillPrice = if survey.free > 0 then Quote.place("drill", survey.floor, owned) else nil,
		crackerPrice = if crackerOpen then Quote.place("cracker", survey.floor, owned) else nil,
		crackerSpot = isHere and crackerOpen and survey.line == "broken" and crackerAt(preview, survey) ~= nil,
		crackerPath = isHere and survey.line == "cracked" and crackerPathOf(preview, survey) ~= nil,
		gems = Store.bagGems(),
		left = if order then math.max(order.goal - order.progress, 0) else 0,
		bagFull = backpack.count >= backpack.capacity,
		cracked = crackedByHand(),
	}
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

-- An outline on the first cell of a belt's way, and chevrons along it.
local function pathSpot(plotIndex: number, floor: number, path: { Flow.Cell }?): Pointer.Spot?
	if path == nil then
		return nil
	end
	local found = Pointer.cells(plotIndex, floor, path[1].x, path[1].z, 1, 1)
	found.height = 2
	local points = {}
	for _, cell in path do
		table.insert(points, WorldConfig.cellToWorld(plotIndex, floor, cell.x, cell.z).Position)
	end
	found.path = points
	return found
end

local function buildingSpot(plotIndex: number, building: Preview.Building): Pointer.Spot
	local width, depth = Kinds.size(building.typeId, building.rot)
	local found = Pointer.cells(plotIndex, building.floor, building.x, building.z, width, depth)
	found.height = 7
	return found
end

-- Machines with a recipe that takes more than one input.
local MIXES: { [string]: boolean } = {}
for _, recipe in Content.recipes do
	if #recipe.inputs > 1 then
		MIXES[recipe.machine] = true
	end
end

-- The machine that the bottleneck suggestion is about.
local slowMachine: Preview.Building? = nil

-- A Drill on a floor whose output has been jammed for a while by a machine that can't keep up, and what to suggest.
local function bottleneckStep(
	plotIndex: number,
	preview: Preview.Preview,
	floor: number
): (Steps.Step?, { [string]: string | number })
	local found: Steps.Step? = nil
	local values: { [string]: string | number } = {}
	local canSplit = Store.unlocks().splitter == true
	preview:each(function(building)
		if found or building.floor ~= floor or Kinds.of[building.typeId] ~= "drill" or building.id < 0 then
			return
		end
		local watch = Machines.watchOf(plotIndex, building.id)
		local def = preview.placement.catalog.byId[building.typeId]
		if watch == nil or watch.reason ~= "outputBlocked" or def == nil then
			return
		end
		for _, cell in Placement.outputs(def, building.x, building.z, building.rot) do
			local toX, toZ = Ports.beside(cell.x, cell.z, building.rot)
			for _, there in Feeds.ends(preview, floor, toX, toZ, building.rot) do
				local seen = if found == nil
						and there.id >= 0
						and Kinds.of[there.typeId] == "machine"
					then Machines.watchOf(plotIndex, there.id)
					else nil
				local advice = seen
					and Bottleneck.advice({
						jammedTicks = watch.held,
						busy = seen.busy,
						reason = seen.reason,
						mixes = MIXES[there.typeId] == true,
						canSplit = canSplit,
					})
				if seen and advice then
					found = {
						id = advice,
						target = "bottleneck",
						pick = nil,
						part = there.typeId,
						anchor = nil,
						patient = true,
						once = true,
					}
					slowMachine = there
					local item = seen.item
					if item then
						values.item = (Strings.status.many :: any)[item] or (Strings.items :: any)[item].name
					end
				end
			end
		end
	end)
	return found, values
end

local function spotOf(
	target: Steps.Target,
	plotIndex: number,
	floor: number,
	preview: Preview.Preview,
	survey: Flow.Survey?,
	part: string?,
	geodes: GeodeSurvey?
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
	elseif geodes and target == "crackerSpot" then
		local at = crackerAt(preview, geodes)
		return if at then Pointer.cells(plotIndex, geodes.floor, at.x, at.z, 2, 2) else nil
	elseif geodes and target == "crackerPath" then
		return pathSpot(plotIndex, geodes.floor, crackerPathOf(preview, geodes))
	elseif geodes and target == "cracker" then
		if geodes.broken then
			return brokenSpot(plotIndex, geodes.broken)
		end
		local cracker = geodes.fed[1] or geodes.crackers[1]
		return if cracker then buildingSpot(plotIndex, cracker) else nil
	elseif target == "bottleneck" then
		return if slowMachine then buildingSpot(plotIndex, slowMachine :: Preview.Building) else nil
	elseif survey == nil then
		return nil
	elseif target == "drillSpot" then
		return freeRock(plotIndex, FLOOR, preview)
	elseif target == "forgeSpot" then
		local at = forgeAt(preview)
		return if at then Pointer.cells(plotIndex, FLOOR, at.x, at.z, 2, 2) else nil
	elseif target == "beltPath" then
		return pathSpot(plotIndex, FLOOR, Flow.path(preview, FLOOR, survey))
	end
	local building = mkOnes(survey, part or "drill")[1]
	return if building then buildingSpot(plotIndex, building) else nil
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
	return { text = text, action = action, part = part }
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

-- An upgrade's name, and what it is good for.
local function upgradeValues(id: string): { [string]: string | number }
	return { name = Wording.upgrade(id), why = Strings.upgradeWhy[id] or "" }
end

-- Showing it ----------------------------------------------------------------------------------------------------------

-- The guide's suggestions that are tips: optional advice goes on the chip at the bottom of the screen (see Tips), not
-- under the quest card and never with an arrow. A suggestion with no tip of its own isn't shown.
local TIP_OF: { [string]: string } = {
	upgrade_part = "upgrade_part",
	join_drill = "join_drill",
}
-- The guide's tip that is up, if any: it goes once the suggestion no longer fits.
local tipShown: string? = nil

local function endTip()
	if tipShown then
		Tips.hide(tipShown)
		tipShown = nil
	end
end

local function nothing()
	pointingFor = nil
	Pointer.show(nil)
	Store.setGuide(nil, nil)
	endTip()
end

-- Drills on the floor the player is standing on.
local function drillsHere(preview: Preview.Preview, floor: number): number
	local count = 0
	preview:each(function(building)
		if building.floor == floor and Kinds.of[building.typeId] == "drill" then
			count += 1
		end
	end)
	return count
end

-- With a Drill in hand on a floor with none yet: a free ore node for it (see freeRock). Nil otherwise: after the first,
-- where Drills go is up to the player.
local function nodeSpot(): Pointer.Spot?
	local part = Store.buildPart()
	if not Store.buildActive() or part == nil or Kinds.of[part] ~= "drill" then
		return nil
	end
	local plotIndex, floor = Aim.standing()
	local preview = Orders.preview()
	if plotIndex == nil or floor == nil or preview == nil or drillsHere(preview, floor) > 0 then
		return nil
	end
	return freeRock(plotIndex, floor, preview)
end

-- Once a second layer is open, the numbers on the right that go to each are pointed out, once: the first time the guide
-- has had nothing to say for a moment.
local travelDone = false
local travelSince: number? = nil
local travelUntil = 0

local function showTravel(now: number): boolean
	if travelDone or Store.deepestFloor() < 2 then
		return false
	elseif travelUntil > 0 then
		if now >= travelUntil then
			travelDone = true
			return false
		end
		Tips.show("travel")
		return true
	end
	local _, floor = Aim.standing()
	if Store.screen() ~= nil or Store.buildActive() or floor == nil then
		travelSince = nil
		return false
	end
	travelSince = travelSince or now
	if now - (travelSince :: number) >= TRAVEL_IDLE_SECONDS then
		travelUntil = now + TRAVEL_SECONDS
		Cues.play("Step")
		return showTravel(now)
	end
	return false
end

-- With nothing to teach, there may still be something new to point at: an upgrade a quest has just put on sale, or the
-- way between layers.
local function showSpotlight(now: number)
	pointingFor = nil
	Pointer.show(nodeSpot())
	local id = Spotlight.current()
	if id and ((Store.upgrades()[id] or 1) > Spotlight.level() or not canBuy(id)) then
		-- Bought, or not something to buy after all: nothing to point at in the Shop.
		Spotlight.stop()
		id = nil
	end
	if id and not Store.buildActive() then
		local screen = Store.screen()
		if screen == "shop" then
			-- Once there, the row to buy, and what it does. Up for as long as the Shop is.
			Spotlight.keep(UPGRADE_SECONDS)
			Store.setGuide(lineFor("buy_upgrade", nil, nil, upgradeValues(id)), `buy_{id}`)
			return
		elseif screen == nil then
			-- Something new to buy is a suggestion: a tip, with the Shop button's dot.
			Store.setGuide(nil, nil)
			Tips.show("shop_upgrade", { name = Wording.upgrade(id) })
			return
		end
	end
	if showTravel(now) then
		return
	end
	Store.setGuide(nil, nil)
end

local function show(
	step: Steps.Step,
	plotIndex: number,
	floor: number,
	preview: Preview.Preview,
	survey: Flow.Survey?,
	values: { [string]: string | number },
	geodes: GeodeSurvey?
)
	local id = step.id
	if step.patient then
		-- A suggestion: a tip, if it has one, and nothing under the quest card or in the world.
		pointingFor = nil
		Pointer.show(nil)
		Store.setGuide(nil, nil)
		local tip = TIP_OF[id]
		if tip ~= tipShown then
			endTip()
		end
		if tip then
			tipShown = tip
			Tips.show(tip, { part = if step.part then Wording.building(step.part) else "" })
		end
		return
	end
	endTip()
	if id == "open_shop" and step.anchor ~= "menu" then
		id = "buy_upgrade"
	end
	if step.pick then
		local isBuilding = Store.buildActive()
		-- With what it's for, where the step has a reason.
		local why = Strings.tutorial[id] and Strings.tutorial[id].why
		local line = (if isBuilding then "pick_part_building" else "pick_part") .. (if why then "_why" else "")
		-- Pressing the key gets it in hand at once. Anyone else has to find the button. With a keyboard the words say
		-- which key, so nothing points at the Build button, which would be another key.
		local anchor: string? = anchorOf(step.pick)
		if not isBuilding and Store.inputMode() == "mouse" then
			anchor = nil
		end
		Store.setGuide(lineFor(line, slotAction(step.pick), step.pick, { why = why or "" } :: Values), anchor)
	else
		local anchor = step.anchor
		if anchor == "done" and Store.inputMode() == "touch" then
			anchor = "build"
		end
		Store.setGuide(lineFor(id, ACTIONS[id], step.part, values), anchor)
	end
	-- Where it goes is marked while it's being picked, too.
	pointingFor = step.target
	if step.target and Store.screen() == nil then
		local drills = if survey then #survey.drills else 0
		local forges = if survey then #survey.forges else 0
		local key = `{step.target} {step.part} {floor} {Orders.version} {drills} {forges}`
		if key ~= spotFor or os.clock() - spotAt > LOOK_SECONDS then
			spotFor, spotAt = key, os.clock()
			spot = spotOf(step.target, plotIndex, floor, preview, survey, step.part, geodes)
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

-- First times ---------------------------------------------------------------------------------------------------------

-- What has been explained, in a notice, this session.
local said: { [string]: boolean } = {}

local function sayOnce(id: string, values: { [string]: string | number }?, tone: string?, icon: string?)
	if said[id] then
		return
	end
	said[id] = true
	local text = Strings.tutorial[id].prompt
	Store.toast(if values then Text.fill(text, values) else text, (tone or "info") :: any, icon or "book")
end

-- The first Sparkling item, while the arrow is on it.
local find: Pointer.Spot? = nil
local findUntil = 0

local function sparklingTimes(): number
	for _, variant in Content.variants do
		if variant.id == "shiny" then
			return variant.multiplier
		end
	end
	return 10
end

-- The first Sparkling item has come up on a belt, or not been seen in time: says what it is, and points at it.
local function firstSparkling(follow: (() -> Vector3?)?)
	sayOnce("first_shiny", { times = sparklingTimes() } :: Values, "rare", "sparkle")
	local at = if follow then follow() else nil
	if follow and at then
		find = { frame = CFrame.new(at), width = 3, depth = 3, height = 2, follow = follow }
		findUntil = os.clock() + FIND_SECONDS
	end
end

local function showFind(): boolean
	local current = find
	if current == nil then
		return false
	end
	local follow = current.follow
	if os.clock() > findUntil or follow == nil or follow() == nil then
		find = nil
		return false
	end
	pointingFor = nil
	Store.setGuide(nil, nil)
	Pointer.show(current)
	return true
end

-- Says once what a Hyper Vein is, the first time one comes up on the player's plot. Returns whether it did.
function Guide.firstVein(): boolean
	if said.first_vein then
		return false
	end
	local tuning = Content.handTools.hyperVein
	sayOnce(
		"first_vein",
		{ hits = tuning.hitsToOvercharge, times = tuning.overchargePermille // 1000 } :: Values,
		"rare",
		"pickaxe"
	)
	return true
end

-- Working out what to say ---------------------------------------------------------------------------------------------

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
	if showFind() then
		return
	end
	local isTracking = now < trackUntil
	local preview = Orders.preview()
	if preview == nil then
		nothing()
		return
	end

	local _, standingOn = Aim.standing()
	local step: Steps.Step? = nil
	local floor = FLOOR
	local survey: Flow.Survey? = nil
	local geodes: GeodeSurvey? = nil
	local values: { [string]: string | number } = {}
	local order = Store.order()
	if isGems and standingOn and order then
		-- A gem quest, on any layer.
		floor = standingOn
		geodes = geodeSurvey(preview, geodeLayer(standingOn) or standingOn)
		local gems = gemState(preview, standingOn, geodes :: GeodeSurvey)
		step = Leads.gem(gems, if Store.buildActive() then Store.buildPart() else nil)
		if step == nil and isTracking and #(geodes :: GeodeSurvey).fed > 0 then
			-- Gems are on their way: show where they come from.
			step = { id = "gems_coming", target = "cracker", pick = nil, part = nil, anchor = nil, patient = false }
		end
		values = { layer = gems.geodeLayer or 2, goal = order.goal, sold = order.progress }
		if gems.crackerOpen and gems.hasGeodes and gems.geodeDrills > 0 and gems.line == "broken" then
			-- What they tripped on: the Drill sends whole Geodes, not gems.
			sayOnce("geodes_whole", nil, nil, "cracker")
		end
	elseif Store.deepestFloor() == Steps.LAYER then
		survey = Flow.survey(preview, FLOOR)
		local state = standing(preview, survey :: Flow.Survey)
		step = Steps.next(state)
		if state.offer then
			values = upgradeValues(state.offer)
		end
	end
	if step == nil and standingOn then
		-- On any layer: a machine that holds up the Drills behind it.
		local slow, slowValues = bottleneckStep(plotIndex, preview, standingOn)
		if slow then
			step, floor, values = slow, standingOn, slowValues
		end
	end

	local isBuilding = Store.buildActive()
	local part = Store.buildPart()
	local busy = `{Orders.version} {isBuilding} {part} {Store.screen()}`
	-- Going somewhere else counts too: what comes up there waits until they've had a look.
	local acts = `{busy} {Store.backpack().count} {Store.bagGems()} {Store.quest()} {standingOn}`
	for _, id in OFFERS do
		acts ..= ` {Store.upgrades()[id]}`
	end
	local shown = pace:update({
		now = now,
		step = step,
		acts = acts,
		busy = busy,
		built = Orders.version,
		held = if isBuilding then part else nil,
		dragging = BuildMode.isDragging(),
		quest = `{Store.deepestFloor()} {Store.quest()}`,
		forced = isTracking,
	})
	if shown == nil then
		if isTracking and showBottleneck(plotIndex, preview) then
			return
		end
		lastId = nil
		endTip()
		showSpotlight(now)
	else
		travelSince = nil
		if isScreenInTheWay() then
			nothing()
		else
			show(shown, plotIndex, floor, preview, survey, values, geodes)
		end
	end
end

-- With a Drill in hand on a floor with no Drill yet, and no free rock in view, the way to one comes first: the arrow at
-- the edge of the screen points there, saying so, instead of at a button for something else, such as the Shop.
local function update()
	refresh()
	if Store.cinematic() or (askedBreak and os.clock() < breakUntil) or find then
		return
	end
	local rock = nodeSpot()
	local rockInView = rock ~= nil and inView(rock.frame.Position)
	if Steps.rockFirst(rock ~= nil, rockInView, pointingFor, 0) then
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
	Reveals.onFirstSparkling = firstSparkling
	Veins.explain = Guide.firstVein
	task.spawn(function()
		while true do
			update()
			task.wait(STEP_SECONDS)
		end
	end)
end

return Guide
