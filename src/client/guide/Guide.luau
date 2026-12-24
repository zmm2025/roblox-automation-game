--!strict
-- Shows a player the one thing they must do next for their Core Quest: a line under the quest on the card, and an arrow
-- at where to do it. The quest lists its steps (see Steps); a quest that only needs time has none, and then there is no
-- line and no arrow. Anything the player might like to do but doesn't have to is a tip, said apart (Store.tip), with no
-- arrow. It only watches and points: nothing here stops them doing something else.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Aim = require(script.Parent.Parent.build.Aim)
local Bottleneck = require(script.Parent.Bottleneck)
local BuildMode = require(script.Parent.Parent.build.BuildMode)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Cues = require("../play/Cues")
local EventChip = require("../ui/hud/EventChip")
local Feeds = require(script.Parent.Parent.build.Feeds)
local FloorProps = require(script.Parent.Parent.factory.FloorProps)
local Flow = require(script.Parent.Flow)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Leads = require(script.Parent.Leads)
local Machines = require(script.Parent.Parent.factory.Machines)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Orders = require(script.Parent.Parent.build.Orders)
local Pace = require(script.Parent.Pace)
local Pick = require(script.Parent.Pick)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Pointer = require(script.Parent.Pointer)
local Ports = require(script.Parent.Parent.build.Ports)
local Preview = require(script.Parent.Parent.build.Preview)
local Prices = require(ReplicatedStorage.Shared.rules.Prices)
local Quote = require(script.Parent.Parent.build.Quote)
local Remembered = require("../state/Remembered")
local Reveals = require("../play/Reveals")
local Slices = require(script.Parent.Slices)
local Sources = require(ReplicatedStorage.Shared.rules.Sources)
local Spotlight = require(script.Parent.Spotlight)
local Steps = require(script.Parent.Steps)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Tips = require("../state/Tips")
local Trace = require(script.Parent.Trace)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local Veins = require("../play/Veins")
local Wording = require("../ui/Wording")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Guide = {}

-- What goes in place of the {names} in what the guide says.
type Values = { [string]: string | number }

local STEP_SECONDS = 0.15

-- How often what is built is looked at again.
local LOOK_SECONDS = 0.5

local FLOOR = Steps.LAYER
-- The upgrades a tip suggests, in this order.
local OFFERS = { "pickaxe_power", "core_boost" }

-- The buttons that go in place of {key}.
local ACTIONS: { [string]: string } = {
	mine_ore = "Mine",
	place_drill = "Place",
	draw_belt = "Place",
	leave_build = "ToggleBuild",
	leave_build_geode = "ToggleBuild",
	upgrade_part = "Upgrade",
}

-- The most of a frame that the search for a place for a Forge takes.
local SEARCH_SECONDS = 0.002

-- How long a press on the quest card keeps pointing at what's holding the quest up.
local TRACK_SECONDS = 8
-- The tag a gem quest asks for.
local GEM_TAG = "gem"

-- Keeps the step steady while the player does it.
local pace = Pace.new()
local lastId: string? = nil

-- How long the layer numbers are suggested, and how long the guide has had nothing to say before they are.
local TRAVEL_SECONDS = 8
local TRAVEL_IDLE_SECONDS = 3

-- Where the arrow is, for the step it is for: worked out once for each step, so that it stays put while the player
-- moves about or looks away, and again only when the step, or what is built, changes.
local spotFor: string? = nil
local spot: Pointer.Spot? = nil

-- Until when a press on the quest card is pointing at what's holding it up.
local trackUntil = 0
-- A break that a press on the stuck-line chip asked to see, and until when.
local askedBreak: { plotIndex: number, floor: number, x: number, z: number }? = nil
local breakUntil = 0

-- How things stand ----------------------------------------------------------------------------------------------------

-- The buildings of a kind on the plot that are below a Level: what to upgrade.
local function lowerOf(preview: Preview.Preview, typeId: string, tier: number): { Preview.Building }
	local found: { Preview.Building } = {}
	preview:each(function(building)
		if building.typeId == typeId and building.tier < tier and building.id >= 0 then
			table.insert(found, building)
		end
	end)
	table.sort(found, function(a, b)
		return if a.floor ~= b.floor then a.floor < b.floor else a.id < b.id
	end)
	return found
end

-- The floor of the first building of a kind on the plot, or nil when there is none.
local function floorOf(preview: Preview.Preview, typeId: string): number?
	local floor: number? = nil
	preview:each(function(building)
		if building.typeId == typeId and building.id >= 0 and (floor == nil or building.floor < floor) then
			floor = building.floor
		end
	end)
	return floor
end

-- How many of a kind of building there are on the plot.
local function countOf(preview: Preview.Preview, typeId: string): number
	local count = 0
	preview:each(function(building)
		if building.typeId == typeId then
			count += 1
		end
	end)
	return count
end

-- Whether an upgrade can be bought now.
local function canBuy(id: string): boolean
	local funds = { cash = Store.cash(), sparks = Store.sparks() }
	return Upgrades.canBuy(Store.upgrades(), id, funds, { tracks = Store.tracks() } :: any)
end

-- An upgrade they can pay for, if they've never bought one.
local function offer(): string?
	local levels = Store.upgrades()
	for _, id in OFFERS do
		if (levels[id] or 1) == 1 and canBuy(id) then
			return id
		end
	end
	return nil
end

-- The Crafter recipe that makes an item, and the names of what goes in, for the step that feeds one.
local function inputsOf(item: string): string
	for _, recipe: any in Content.recipes do
		for _, output in recipe.outputs or {} do
			if output.item == item and recipe.machine == "assembler" and not recipe.boosted then
				local names = {}
				for _, input in recipe.inputs do
					table.insert(names, Wording.item(input.item))
				end
				return Wording.together(names)
			end
		end
	end
	return ""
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

-- The search for a place for a Forge, and what was built when it began. On a full floor it takes about 0.2 s in all, so
-- it is done over many frames, and begins again when something is built.
local forgeSearch: Slices.Job<Flow.Cell>? = nil
local forgeSearchFor: string? = nil

-- Where a Forge goes, if anywhere, and whether that is still being worked out.
local function forgeAt(preview: Preview.Preview): (Flow.Cell?, boolean)
	local key = builtKey(preview)
	if forgeSearch == nil or key ~= forgeSearchFor then
		local started = Slices.new(function(rest): Flow.Cell?
			return Flow.forgeSpot(preview, FLOOR, rest)
		end)
		forgeSearch, forgeSearchFor = started, key
		-- A new player's floor needs no more than this.
		started:run(SEARCH_SECONDS)
	end
	local search = forgeSearch :: Slices.Job<Flow.Cell>
	return search.result, not search.done
end

local function searchOn()
	if forgeSearch and not forgeSearch.done then
		forgeSearch:run(SEARCH_SECONDS)
	end
end

local function beltPathOf(preview: Preview.Preview, survey: Flow.Survey): { Flow.Cell }?
	return place(preview, "belt", function()
		return Flow.path(preview, FLOOR, survey)
	end)
end

-- How floor 1's Drills and Forges are joined up. Followed again only when something is built.
local function surveyOf(preview: Preview.Preview): Flow.Survey
	return place(preview, "survey", function()
		return Flow.survey(preview, FLOOR)
	end)
end

-- How things stand, for Steps. `survey` is floor 1's, for layer 1's steps. `forgeSpot` is whether there is a place for
-- a Forge.
local function standing(preview: Preview.Preview, survey: Flow.Survey, goal: any, forgeSpot: boolean): Steps.State
	local unlocks = Store.unlocks()
	local owned = preview:owned()
	local cash = Store.cash() - Orders.owed()
	local order = Store.order()
	local backpack = Store.backpack()
	local plotIndex, floor = Aim.standing()
	local forgePrice = if unlocks.forge then Quote.place("forge", FLOOR, owned) else nil
	local item = goal.item
	local itemFloor = if item then Sources.layerOf(item) else nil
	local lower = if goal.kind == "have" then lowerOf(preview, goal.id, goal.tier or 1) else {}
	-- With none of them at all, wherever the player is: what to place goes there.
	local partFloor = if lower[1]
		then lower[1].floor
		elseif goal.kind == "have" then floorOf(preview, goal.id) or (if plotIndex then floor else nil)
		else nil
	return {
		goal = goal,
		left = if order then math.max(order.goal - order.progress, 0) else 0,
		progress = if order then order.progress else 0,
		bag = backpack.count,
		bagSize = backpack.capacity,
		cash = cash,
		drillPrice = if unlocks.drill and #Flow.freeNodes(preview, FLOOR) > 0
			then Quote.place("drill", FLOOR, owned)
			else nil,
		forgePrice = forgePrice,
		forgeSpot = forgeSpot and forgePrice ~= nil,
		isHome = plotIndex ~= nil and floor == FLOOR,
		standing = if plotIndex then floor else nil,
		isBuilding = Store.buildActive(),
		part = Store.buildPart(),
		drills = #survey.drills,
		forges = #survey.forges,
		ore = survey.ore,
		bars = survey.bars,
		raw = survey.raw > 0,
		fed = survey.fed,
		joined = survey.hungry ~= nil,
		loose = survey.loose,
		lower = #lower,
		partFloor = partFloor,
		crafters = countOf(preview, "assembler"),
		lifts = countOf(preview, "lift"),
		generators = countOf(preview, "generator"),
		itemFloor = if itemFloor and itemFloor < Store.deepestFloor() then itemFloor else nil,
	}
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
	local key = `{Store.deepestFloor()} {Store.quest()}`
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

-- The node to mine: the first one to begin with, as it's by the Core, and then whichever is nearest. Back on layer 1
-- after a Recore, whichever is nearest from the start: the player knows the way, and may stand anywhere.
local function oreSpot(plotIndex: number, preview: Preview.Preview): Pointer.Spot?
	local at: Flow.Cell = Content.floors[FLOOR].nodes[1]
	local size = Content.nodeSize
	if Store.quest() > 1 or Store.backpack().count > 0 or Store.recore().count > 0 then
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

-- A Drill on a floor whose output has been jammed for a while by a machine that can't keep up: what to suggest, and the
-- item it waits for.
local function bottleneckTip(plotIndex: number, preview: Preview.Preview, floor: number): (string?, Values)
	local found: string? = nil
	local values: Values = {}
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
					found = advice
					values.part = Wording.building(there.typeId)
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

-- The first building of a kind on a floor, or anywhere.
local function firstOf(preview: Preview.Preview, typeId: string, floor: number?): Preview.Building?
	local found: Preview.Building? = nil
	preview:each(function(building)
		if building.typeId == typeId and building.id >= 0 and (floor == nil or building.floor == floor) then
			if found == nil or building.id < (found :: Preview.Building).id then
				found = building
			end
		end
	end)
	return found
end

local function spotOf(
	step: Steps.Step,
	plotIndex: number,
	floor: number,
	preview: Preview.Preview,
	survey: Flow.Survey?,
	geodes: GeodeSurvey?
): Pointer.Spot?
	local target = step.target
	if target == "ore" then
		return oreSpot(plotIndex, preview)
	elseif target == "core" then
		local core = Content.core
		local found = Pointer.cells(plotIndex, floor, core.x, core.z, core.width, core.depth)
		-- Just over its intake: the arrow hangs beside the column, which is too tall to float over.
		found.height = 5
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
	elseif target == "crafter" then
		local crafter = firstOf(preview, "assembler", floor) or firstOf(preview, "assembler")
		return if crafter then buildingSpot(plotIndex, crafter) else nil
	elseif target == "upgrade" then
		local order = Store.order()
		local building = lowerOf(preview, step.part or "forge", if order and order.tier then order.tier else 2)[1]
		return if building then buildingSpot(plotIndex, building) else nil
	elseif survey == nil then
		return nil
	elseif target == "drillSpot" then
		return freeRock(plotIndex, FLOOR, preview)
	elseif target == "forgeSpot" then
		local at = (forgeAt(preview))
		return if at then Pointer.cells(plotIndex, FLOOR, at.x, at.z, 2, 2) else nil
	elseif target == "beltPath" then
		local path = beltPathOf(preview, survey)
		local stop = if path == nil then Flow.stop(preview, survey) else nil
		return if stop then brokenSpot(plotIndex, stop) else pathSpot(plotIndex, FLOOR, path)
	elseif target == "hungryForge" then
		return if survey.hungry then buildingSpot(plotIndex, survey.hungry) else nil
	end
	return nil
end

local function lineFor(id: string, action: string?, part: string?, values: Values?): Store.Guide?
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

-- What the Build bar holds, slot by slot.
local function slotsOf(): { string }
	local ids: { string } = {}
	for index, slot in Store.hotbar() do
		ids[index] = slot.buildingId
	end
	return ids
end

-- Showing it ----------------------------------------------------------------------------------------------------------

-- The guide's tip that is up, if any, and with what: it goes once the suggestion no longer fits. See Tips.
local tipShown: string? = nil
local tipValues = ""

local function endTip()
	if tipShown then
		Tips.hide(tipShown)
		tipShown = nil
	end
end

-- Asks for a tip, or none, in place of the one that is up.
local function showTip(id: string?, values: Values?)
	local key = if values then table.concat({ values.part or "", values.item or "", values.name or "" }, "|") else ""
	if id ~= tipShown or key ~= tipValues then
		endTip()
	end
	if id then
		tipShown = id
		tipValues = key
		Tips.show(id, values)
	end
end

local function nothing()
	spotFor = nil
	Pointer.show(nil)
	Store.setGuide(nil, nil)
	endTip()
end

local function show(
	step: Steps.Step,
	plotIndex: number,
	floor: number,
	preview: Preview.Preview,
	survey: Flow.Survey?,
	values: Values,
	geodes: GeodeSurvey?
)
	local id = step.id
	-- The way back is by a button, so the arrow in the world is only for when there is none.
	local atButton = false
	if step.pick then
		-- The step's own words, with the key that picks the part.
		local how = Pick.how(step.pick, slotsOf(), Store.buildActive(), Store.inputMode())
		local own = Strings.tutorial[id].prompt
		local said = Text.fill(Text.fill(own, { part = Wording.building(step.pick) }), values)
		Store.setGuide(lineFor(how.line, how.action, step.pick, { step = said } :: Values), how.anchor)
	else
		local anchor = step.anchor
		if anchor == "done" and Store.inputMode() == "touch" then
			anchor = "build"
		elseif anchor == Steps.HOME then
			anchor = if EventChip.goesHome() then "eventGo" else nil
		end
		Store.setGuide(lineFor(id, ACTIONS[id], step.part, values), anchor)
		atButton = id == "go_home" and anchor ~= nil
	end
	-- Where it goes is marked while it's being picked, too. Worked out once for the step: see `spotFor`.
	if step.target and not atButton and Store.screen() == nil then
		local key = `{Pace.keyOf(step)} {floor} {builtKey(preview)}`
		if key ~= spotFor then
			spotFor = key
			spot = spotOf(step, plotIndex, floor, preview, survey, geodes)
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

-- What a press on the quest card points at when there is no step: the first place on this floor where a line stops.
-- Returns whether there was one.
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
	spotFor = nil
	Store.setGuide(lineFor("track_broken", nil, nil), nil)
	Pointer.show(brokenSpot(plotIndex, broken))
	if lastId ~= "track_broken" then
		lastId = "track_broken"
		Cues.play("Step")
	end
	return true
end

-- Tips ----------------------------------------------------------------------------------------------------------------

-- Once a second layer is open, the numbers on the right that go to each are suggested, once ever (state/Remembered):
-- the first time there has been nothing else to suggest for a moment.
local travelDone = false
local travelSince: number? = nil
local travelUntil = 0

local function travelTip(now: number): boolean
	if travelDone or Store.deepestFloor() < 2 or Remembered.isTold("travel") then
		return false
	elseif travelUntil > 0 then
		if now >= travelUntil then
			travelDone = true
			Remembered.tell("travel")
			return false
		end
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
		return true
	end
	return false
end

-- The one thing worth suggesting now, if any, as a tip (Strings.tips) and what to fill it with: a machine that holds a
-- line up, a building a quest has just let go up a Level, an upgrade on sale, or the way between layers. Never the same
-- as the step.
local function pickTip(now: number, plotIndex: number, preview: Preview.Preview, step: Steps.Step?): (string?, Values?)
	local _, standingOn = Aim.standing()
	if standingOn then
		local advice, values = bottleneckTip(plotIndex, preview, standingOn)
		if advice then
			return advice, values
		end
	end
	if step == nil or step.id ~= "upgrade_part" then
		local cash = Store.cash() - Orders.owed()
		for _, kind in { "drill", "forge" } do
			local tier = Store.tiers()[kind] or 1
			local lower = if tier >= 2 then lowerOf(preview, kind, tier)[1] else nil
			if lower and Prices.upgrade(kind, lower.floor, lower.tier + 1) <= cash then
				return "upgrade_part", { part = Wording.building(kind) } :: Values
			end
		end
	end
	local id = Spotlight.current()
	if id and ((Store.upgrades()[id] or 1) > Spotlight.level() or not canBuy(id)) then
		-- Bought, or not something to buy after all.
		Spotlight.stop()
		id = nil
	end
	id = id or offer()
	if id then
		return "shop_upgrade", { name = Wording.upgrade(id) } :: Values
	end
	if step == nil and travelTip(now) then
		return "travel", nil
	end
	return nil, nil
end

-- First times ---------------------------------------------------------------------------------------------------------

-- What has been explained, in a notice, once ever: see state/Remembered.
local function sayOnce(id: string, values: Values?, tone: string?, icon: string?)
	if Remembered.isTold(id) then
		return
	end
	Remembered.tell(id)
	local text = Strings.tutorial[id].prompt
	Store.toast(if values then Text.fill(text, values) else text, (tone or "info") :: any, icon or "book")
end

local function shinyTimes(): number
	for _, variant in Content.variants do
		if variant.id == "shiny" then
			return variant.multiplier
		end
	end
	return 10
end

-- The first Shiny item has come up on a belt: says what it is, in a notice. The arrow is only ever for a step, so it
-- doesn't go after the item.
local function firstShiny(_follow: (() -> Vector3?)?)
	sayOnce("first_shiny", { times = shinyTimes() } :: Values, "rare", "sparkle")
end

-- Says once what a Hyper Vein is, the first time one comes up on the player's plot. Returns whether it did.
function Guide.firstVein(): boolean
	if Remembered.isTold("first_vein") then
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

-- The quest under way, if it has one to do: not while it waits to be claimed, or for the way down.
local function questNow(): any
	local order = Store.order()
	if order == nil or order.claimable or order.ready or order.recore then
		return nil
	end
	local quests = Content.quests[Store.deepestFloor()]
	return quests and quests[Store.quest()]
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
	local preview = Orders.preview()
	if preview == nil then
		nothing()
		return
	end
	local asked = askedBreak
	if asked and now < breakUntil and asked.plotIndex == plotIndex then
		spotFor = nil
		Store.setGuide(lineFor("track_broken", nil, nil), nil)
		Pointer.show(brokenSpot(plotIndex, asked :: any))
		if lastId ~= "track_broken" then
			lastId = "track_broken"
			Cues.play("Step")
		end
		return
	end
	local isTracking = now < trackUntil

	local _, standingOn = Aim.standing()
	local quest = questNow()
	local step: Steps.Step? = nil
	local floor = FLOOR
	local survey: Flow.Survey? = nil
	local geodes: GeodeSurvey? = nil
	local values: Values = {}
	local order = Store.order()
	if quest and quest.steps and order then
		survey = surveyOf(preview)
		-- After a Recore, a goal for what a belt brings counts what the player carries too: the card's says which.
		local goal: any = table.clone(quest.goal)
		goal.by = order.by
		-- Finding a place for a Forge tries every belt on the floor, so it is only done while a step needs to know.
		local lines = survey :: Flow.Survey
		local forgeCell: Flow.Cell?, isSearching = nil, false
		if table.find(quest.steps, "forge") and #lines.drills > 0 and (goal.kind == "have" or lines.bars == "none") then
			forgeCell, isSearching = forgeAt(preview)
			if isSearching and not isScreenInTheWay() then
				-- What is on screen stays until then.
				return
			end
		end
		local state = standing(preview, lines, goal, forgeCell ~= nil)
		local name, made = Steps.current(quest.steps, state)
		step = made
		if name == "cracker" and isGems then
			-- A gem quest: Leads knows the Geode rocks, on whichever layer has them.
			local here = standingOn or geodeLayer(Store.deepestFloor()) or Store.deepestFloor()
			geodes = geodeSurvey(preview, geodeLayer(here) or here)
			local gems = gemState(preview, here, geodes :: GeodeSurvey)
			step = Leads.gem(gems, if Store.buildActive() then Store.buildPart() else nil)
			if standingOn then
				floor = here
			elseif step then
				-- There is something to do, and it isn't here.
				step = Steps.goHome(nil)
			end
			values = {
				layer = gems.geodeLayer or 2,
				goal = NumberFormat.commas(order.goal),
				sold = NumberFormat.commas(order.progress),
			}
			if
				standingOn
				and gems.crackerOpen
				and gems.hasGeodes
				and gems.geodeDrills > 0
				and gems.line == "broken"
			then
				-- What they tripped on: the Drill sends whole Geodes, not gems.
				sayOnce("geodes_whole", nil, nil, "cracker")
			end
		elseif step and step.target == "crafter" then
			floor = standingOn or FLOOR
			values = { inputs = inputsOf(quest.goal.item or "") }
		elseif step and step.id == "go_floor" then
			values = { layer = state.itemFloor or 1 }
		elseif step and step.id == "go_part" then
			values = { layer = state.partFloor or 1, part = Wording.building(quest.goal.id or "forge") }
		elseif step and step.id == "place_crafter" then
			values = { item = Wording.item(quest.goal.item or "sunstone_ore") }
		elseif step and step.id == "place_lift" then
			-- What has to come down, not what is made from it.
			local wanted = quest.goal.item or "sunstone_ore"
			values = { item = Wording.item(Sources.fromAbove(wanted) or wanted) }
		end
	end

	local isBuilding = Store.buildActive()
	local part = Store.buildPart()
	local shown = pace:update({
		now = now,
		step = step,
		built = Orders.version,
		held = if isBuilding then part else nil,
		dragging = BuildMode.isDragging(),
	})
	showTip(pickTip(now, plotIndex, preview, shown))
	if shown == nil then
		lastId = nil
		if isTracking and showBottleneck(plotIndex, preview) then
			return
		end
		nothing()
	elseif isScreenInTheWay() then
		nothing()
	else
		travelSince = nil
		show(shown, plotIndex, floor, preview, survey, values, geodes)
	end
end

-- Points at whatever is holding up the quest for a few seconds: what a press on the quest card does.
function Guide.track()
	trackUntil = os.clock() + TRACK_SECONDS
	refresh()
end

-- Points at where a line breaks for a few seconds, wherever it is: what a press on the stuck-line chip does.
function Guide.showBreak(plotIndex: number, floor: number, x: number, z: number)
	askedBreak = { plotIndex = plotIndex, floor = floor, x = x, z = z }
	breakUntil = os.clock() + TRACK_SECONDS
	refresh()
end

-- Stops pointing at a break that showBreak pointed at: it has been mended.
function Guide.endBreak()
	if askedBreak then
		askedBreak = nil
		breakUntil = 0
		refresh()
	end
end

function Guide.start()
	Pointer.start()
	RunService.Heartbeat:Connect(searchOn)
	Reveals.onFirstShiny = firstShiny
	Veins.explain = Guide.firstVein
	task.spawn(function()
		while true do
			refresh()
			task.wait(STEP_SECONDS)
		end
	end)
end

return Guide
