--!strict
-- Shows a player the one thing they must do next for their Core Quest: a line under the quest on the card, and an arrow
-- at where to do it. The quest lists its steps (see Steps); a quest that only needs time has none, and then there is no
-- line and no arrow. Anything the player might like to do but doesn't have to is a tip, said apart (Store.tip), with no
-- arrow. It only watches and points: nothing here stops them doing something else.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Advice = require(script.Parent.Advice)
local Aim = require(script.Parent.Parent.build.Aim)
local Bottleneck = require(script.Parent.Bottleneck)
local BuildMode = require(script.Parent.Parent.build.BuildMode)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Cues = require("../play/Cues")
local EventChip = require("../ui/hud/EventChip")
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local Feeds = require(script.Parent.Parent.build.Feeds)
local FloorProps = require(script.Parent.Parent.factory.FloorProps)
local Flow = require(script.Parent.Flow)
local Hints = require("../input/Hints")
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Leads = require(script.Parent.Leads)
local Machines = require(script.Parent.Parent.factory.Machines)
local Mend = require(script.Parent.Mend)
local Nudges = require("../state/Nudges")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Orders = require(script.Parent.Parent.build.Orders)
local Pace = require(script.Parent.Pace)
local Pick = require(script.Parent.Pick)
local Places = require(script.Parent.Places)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Pointer = require(script.Parent.Pointer)
local Ports = require(script.Parent.Parent.build.Ports)
local Preview = require(script.Parent.Parent.build.Preview)
local Prices = require(ReplicatedStorage.Shared.rules.Prices)
local Quote = require(script.Parent.Parent.build.Quote)
local Rebuild = require(script.Parent.Parent.build.Rebuild)
local Remembered = require("../state/Remembered")
local Reveals = require("../play/Reveals")
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local Sources = require(ReplicatedStorage.Shared.rules.Sources)
local Stalled = require(script.Parent.Stalled)
local Steps = require(script.Parent.Steps)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Tips = require("../state/Tips")
local Trace = require(script.Parent.Trace)
local Veins = require("../play/Veins")
local Viewport = require("../ui/Viewport")
local Wording = require("../ui/Wording")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Guide = {}

-- What goes in place of the {names} in what the guide says.
type Values = { [string]: string | number }

local STEP_SECONDS = 0.15

-- How often what is built is looked at again.
local LOOK_SECONDS = 0.5

local FLOOR = Steps.LAYER

-- The buttons that go in place of {key}.
local ACTIONS = Hints.tutorial

-- The steps about a building that is there already, whose words go by what the player has in hand.
local HOW: { [string]: (hand: Pick.Hand, part: string?) -> Pick.How } = {
	resume_part = Pick.resume,
	turn_part = Pick.turn,
	clear_belt = Pick.clear,
	rebuild_layer = Pick.rebuild,
}

-- The most of a frame that the searches take, for a place for a Forge and for what gets a stopped quest going.
local SEARCH_SECONDS = 0.002

-- How long a press on the quest card keeps pointing at what's holding the quest up.
local TRACK_SECONDS = 8
-- The tag a gem quest asks for.
local GEM_TAG = "gem"

-- Keeps the step steady while the player does it.
local pace = Pace.new()
local lastId: string? = nil
-- What its line is filled in with, for as long as it is kept.
local shownValues: Values = {}
-- And what it does, if it gets a stopped quest going.
local shownFix: Mend.Fix? = nil

-- What has been worked out from the buildings. That goes for where the arrow is, too: once for each step, so that it stays
-- put while the player moves about or looks away, and again only when the step, or what is built, changes.
local places = Places.new(SEARCH_SECONDS)

-- What gets a quest to sell something going again, once it has stopped.
local stalled = Stalled.new(SEARCH_SECONDS)
-- Whether the last refresh asked for what gets the quest going again.
local isMendAsked = false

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

local builtSeen = ""
local builtSeenAt = -math.huge

-- What is built, in short: changes when anything is built, removed, moved, upgraded or paused, by the player or not (a
-- floor built again from its blueprint). Worked out at most twice a second.
local function builtKey(preview: Preview.Preview): string
	local now = os.clock()
	if now - builtSeenAt >= LOOK_SECONDS then
		local count, sum = 0, 0
		preview:each(function(building)
			count += 1
			sum += building.id * 7 + building.x * 31 + building.z * 17 + building.rot + building.tier * 3
			sum += if building.paused then building.id * 13 + 5 else 0
		end)
		builtSeen, builtSeenAt = `{count} {sum}`, now
	end
	return `{Orders.version} {builtSeen}`
end

-- Where a Forge goes, if anywhere, and whether that is still being worked out. On a full floor that takes about 0.2 s in
-- all, so it is done over many frames, and begins again when something is built. `wholeOnly` is as for Flow.forgeSpot.
local function forgeAt(preview: Preview.Preview, wholeOnly: boolean): (Flow.ForgeSpot?, boolean)
	return places:search(`forge {wholeOnly}`, function(rest): Flow.ForgeSpot?
		return Flow.forgeSpot(preview, FLOOR, rest, wholeOnly)
	end)
end

-- How floor 1's Drills and Forges are joined up. Followed again only when something is built.
local function surveyOf(preview: Preview.Preview): Flow.Survey
	return places:of("survey", function()
		return Flow.survey(preview, FLOOR)
	end)
end

-- What that comes to for Steps.
local function factsOf(preview: Preview.Preview, survey: Flow.Survey): Flow.Facts
	return places:of("facts", function()
		return Flow.facts(preview, FLOOR, survey)
	end)
end

-- How things stand, for Steps. `survey` is floor 1's, for layer 1's steps. `forgeSpot` is the place for a Forge, if any.
local function standing(
	preview: Preview.Preview,
	survey: Flow.Survey,
	goal: any,
	forgeSpot: Flow.ForgeSpot?
): Steps.State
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
	local state: any = {
		goal = goal,
		left = if order then math.max(order.goal - order.progress, 0) else 0,
		progress = if order then order.progress else 0,
		bag = backpack.count,
		bagSize = backpack.capacity,
		cash = cash,
		idle = stalled:idle(os.clock()),
		drillPrice = if unlocks.drill and #Flow.freeNodes(preview, FLOOR) > 0
			then Quote.place("drill", FLOOR, owned)
			else nil,
		forgePrice = forgePrice,
		upgradePrice = if lower[1] then Prices.upgrade(goal.id, lower[1].floor, lower[1].tier + 1) else nil,
		forgeSpot = if forgeSpot == nil or forgePrice == nil then nil elseif forgeSpot.onBelt then "belt" else "drill",
		isHome = plotIndex ~= nil and floor == FLOOR,
		standing = if plotIndex then floor else nil,
		isBuilding = Store.buildActive(),
		part = Store.buildPart(),
		lower = #lower,
		partFloor = partFloor,
		crafters = countOf(preview, "assembler"),
		lifts = countOf(preview, "lift"),
		generators = countOf(preview, "generator"),
		itemFloor = if itemFloor and itemFloor < Store.deepestFloor() then itemFloor else nil,
	}
	for key, value in factsOf(preview, survey) :: any do
		state[key] = value
	end
	return state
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
	return places:of(`cracker {survey.floor}`, function()
		local ids = {}
		for _, drill in survey.drills do
			table.insert(ids, drill.id)
		end
		return Flow.crackerSpot(preview, survey.floor, ids)
	end)
end

local function crackerPathOf(preview: Preview.Preview, survey: GeodeSurvey): { Flow.Cell }?
	return places:of(`crackerPath {survey.floor}`, function()
		return Flow.pathFrom(preview, survey.floor, survey.fed, { "geode" })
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
local function oreSpot(plotIndex: number, floor: number, preview: Preview.Preview): Pointer.Spot?
	local at: Flow.Cell = Content.floors[floor].nodes[1]
	local size = Content.nodeSize
	if floor > FLOOR or Store.quest() > 1 or Store.backpack().count > 0 or Store.recore().count > 0 then
		at = nearestOf(plotIndex, floor, Flow.freeNodes(preview, floor)) or at
	end
	return Pointer.cells(plotIndex, floor, at.x, at.z, size, size)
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
	found.height, found.isLow = 2, true
	return found
end

-- An outline on the first cell of a belt's way, and chevrons along it.
local function pathSpot(plotIndex: number, floor: number, path: { Flow.Cell }?): Pointer.Spot?
	if path == nil then
		return nil
	end
	local found = Pointer.cells(plotIndex, floor, path[1].x, path[1].z, 1, 1)
	found.height, found.isLow = 2, true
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
	found.building = { plotIndex = plotIndex, id = building.id }
	return found
end

-- A place on the floor, or on a belt, for a machine.
local function placeSpot(plotIndex: number, floor: number, at: Flow.Cell, width: number, depth: number): Pointer.Spot
	local found = Pointer.cells(plotIndex, floor, at.x, at.z, width, depth)
	found.height, found.isLow = 2, true
	return found
end

-- Where a fix is.
local function fixSpot(plotIndex: number, fix: Mend.Fix): Pointer.Spot?
	local at = fix.spot
	local rocks = fix.rocks
	if fix.path then
		return pathSpot(plotIndex, fix.floor, fix.path)
	elseif at then
		return placeSpot(plotIndex, fix.floor, at, at.width, at.depth)
	elseif rocks then
		local rock = nearestOf(plotIndex, fix.floor, rocks)
		local size = Content.nodeSize
		local found = if rock then Pointer.cells(plotIndex, fix.floor, rock.x, rock.z, size, size) else nil
		if found then
			found.label = Strings.hud.rockThisWay
		end
		return found
	elseif fix.building then
		local found = buildingSpot(plotIndex, fix.building)
		if Ports.solid[Kinds.of[fix.building.typeId]] ~= true then
			-- Down on the belt.
			found.height, found.isLow = 2, true
		end
		return found
	end
	return nil
end

-- Machines with a recipe that takes more than one input.
local MIXES: { [string]: boolean } = {}
for _, recipe in Content.recipes do
	if #recipe.inputs > 1 then
		MIXES[recipe.machine] = true
	end
end

-- A Drill on a floor whose output has been jammed for a while by a machine that can't keep up: what to suggest, and the
-- kind of machine.
local function bottleneckTip(plotIndex: number, preview: Preview.Preview, floor: number): (string?, string?)
	local found: string? = nil
	local kind: string? = nil
	local canSplit = Store.unlocks().splitter == true
	local counts: { [string]: number } = {}
	preview:each(function(building)
		counts[building.typeId] = (counts[building.typeId] or 0) + 1
	end)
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
				local held = seen
					and Bottleneck.advice({
						jammedTicks = watch.held,
						busy = seen.busy,
						reason = seen.reason,
						mixes = MIXES[there.typeId] == true,
						canSplit = canSplit,
						count = counts[there.typeId],
					})
				if held then
					found, kind = held, there.typeId
				end
			end
		end
	end)
	return found, kind
end

local lookForBottleneck = Bottleneck.looker()

-- The same, looked for once a second, and at once when something is built, the player goes to another floor or a Splitter
-- is unlocked.
local function bottleneckNow(
	now: number,
	plotIndex: number,
	preview: Preview.Preview,
	floor: number
): (string?, string?)
	local key = `{plotIndex} {floor} {Store.unlocks().splitter == true} {builtKey(preview)}`
	return lookForBottleneck(now, key, function()
		return bottleneckTip(plotIndex, preview, floor)
	end)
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
	geodes: GeodeSurvey?,
	wholeOnly: boolean,
	fix: Mend.Fix?
): (Pointer.Spot?, boolean?)
	local target = step.target
	if target == "ore" then
		return oreSpot(plotIndex, floor, preview)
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
		return if at then placeSpot(plotIndex, geodes.floor, at, 2, 2) else nil
	elseif geodes and target == "crackerPath" then
		return pathSpot(plotIndex, geodes.floor, crackerPathOf(preview, geodes))
	elseif geodes and target == "cracker" then
		if geodes.broken then
			return brokenSpot(plotIndex, geodes.broken)
		end
		local cracker = geodes.fed[1] or geodes.crackers[1]
		return if cracker then buildingSpot(plotIndex, cracker) else nil
	elseif fix and target == "fix" then
		return fixSpot(plotIndex, fix)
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
		local at, isSearching = forgeAt(preview, wholeOnly)
		return if at then placeSpot(plotIndex, FLOOR, at, 2, 2) else nil, isSearching
	end
	local mark = if target then Flow.mark(preview, FLOOR, survey, target :: Steps.Target) else nil
	if mark == nil then
		return nil
	elseif mark.stop then
		return brokenSpot(plotIndex, mark.stop)
	elseif mark.building then
		return buildingSpot(plotIndex, mark.building)
	end
	return pathSpot(plotIndex, FLOOR, mark.path)
end

local function lineFor(id: string, action: string?, part: string?, values: Values?): Store.Guide?
	local line = Strings.tutorial[id]
	if line == nil then
		return nil
	end
	local text = Hints.words(line, action)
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

-- The key of the guide's tip that is up or waiting, if any: it goes once it no longer fits. See Tips.
local tipShown: string? = nil

local function endTip()
	if tipShown then
		Tips.hide(tipShown)
		tipShown = nil
	end
end

-- Asks for a tip, or none, in place of the one that is up.
local function showTip(want: Advice.Want?)
	local key = want and want.key
	if key ~= tipShown then
		endTip()
		tipShown = key
	end
	if want then
		local name = want.name
		local values: Values = {}
		if name then
			-- The words have one or the other.
			if want.words == "shop_upgrade" then
				values.name = Wording.upgrade(name)
			else
				values.part = Wording.building(name)
			end
		end
		Tips.show(want.words, values, nil, want.key)
	end
end

-- The steps that are about something on a line, or missing from one: not those for ore, the Core Drill or a new rock.
local ON_LINE: { [string]: boolean } = {
	beltPath = true,
	ownPath = true,
	forgePath = true,
	forgeSpot = true,
	hungryForge = true,
	paused = true,
	clash = true,
	drillTurn = true,
	forgeTurn = true,
	cracker = true,
	crackerSpot = true,
	crackerPath = true,
	fix = true,
}
-- The cell that such a step points at, while the line says it.
local lineCell: { floor: number, x: number, z: number }? = nil

-- Nothing is asked of the player: no line and no arrow. That is when a tip has its time, so it isn't touched.
local function clear()
	lineCell = nil
	places:unmark()
	Pointer.show(nil)
	Store.setGuide(nil, nil)
end

-- Not the time for any of it: no line, no arrow and no tip.
local function nothing()
	clear()
	endTip()
end

-- What to say for a step, by what the player is using and has in hand, and the button to point at. With {key} in it only
-- when the button for its action does what it says now: see Hints.
function Guide.say(step: Steps.Step, values: Values): (Store.Guide?, string?)
	local id = step.id
	local anchor = step.anchor
	if anchor == "done" and Store.inputMode() == "touch" then
		anchor = "build"
	elseif anchor == Steps.HOME then
		anchor = if EventChip.goesHome() then "eventGo" else nil
	end
	local how: Pick.How = { line = id, action = ACTIONS[id], anchor = anchor }
	local layer = if anchor then string.match(anchor, "^floor(%d+)$") else nil
	local hand: Pick.Hand = {
		mode = Store.inputMode(),
		isBuilding = Store.buildActive(),
		tool = Store.buildTool(),
		part = Store.buildPart(),
		carry = Store.buildCarry(),
	}
	if step.pick then
		how = Pick.how(step.pick, slotsOf(), Store.buildActive(), Store.inputMode())
	elseif HOW[id] then
		how = HOW[id](hand, step.part)
	elseif not Hints.isOwn(Strings.tutorial[id]) then
		-- Its own line doesn't say how with what the player is using.
		if step.place then
			how = Pick.place(step.place)
		elseif anchor and layer then
			how = Pick.layer(anchor, hand, Viewport.compact())
		elseif anchor == "eventGo" then
			how = Pick.press(anchor)
		end
	end
	-- For a line that says how to do any step, this step's own words.
	local said = Text.fill(Strings.tutorial[id].prompt, values)
	-- With a Belt to pick, they are about the machine that it is for.
	local part = step.part or step.pick
	if part then
		said = Text.fill(said, { part = Wording.building(part) })
	end
	local all = table.clone(values)
	all.step = said
	all.layer = tonumber(layer) or all.layer
	local line = lineFor(how.line, how.action, part, all)
	if line then
		-- For the card of the part in hand, which says when it is this one that is asked for.
		line.part = step.place
		-- For a press on another kind of building, which then says which one is meant: see BuildMode.
		line.upgrade = if id == "upgrade_part" then step.part else nil
	end
	return line, how.anchor
end

local function show(
	step: Steps.Step,
	plotIndex: number,
	floor: number,
	preview: Preview.Preview,
	survey: Flow.Survey?,
	values: Values,
	geodes: GeodeSurvey?,
	wholeOnly: boolean,
	fix: Mend.Fix?
)
	local id = step.id
	local line, anchor = Guide.say(step, values)
	Store.setGuide(line, anchor)
	-- The way back is by a button, so the arrow in the world is only for when there is none.
	local atButton = id == "go_home" and anchor ~= nil
	-- Where it goes is marked while it's being picked, too. Worked out once for the step: see `spotFor`.
	if step.target and not atButton and Store.screen() == nil then
		local spot: Pointer.Spot? = places:mark(`{Pace.keyOf(step)} {floor}`, function(): (Pointer.Spot?, boolean?)
			return spotOf(step, plotIndex, floor, preview, survey, geodes, wholeOnly, fix)
		end)
		Pointer.show(spot)
		lineCell = nil
		if spot and ON_LINE[step.target] then
			local onFloor, x, z = WorldConfig.worldToCell(plotIndex, spot.frame.Position + Vector3.yAxis)
			if onFloor and x and z then
				lineCell = { floor = onFloor, x = x, z = z }
			end
		end
	else
		lineCell = nil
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
	places:unmark()
	Store.setGuide(lineFor("track_broken", nil, nil), nil)
	Pointer.show(brokenSpot(plotIndex, broken))
	lineCell = { floor = broken.floor, x = broken.x, z = broken.z }
	if lastId ~= "track_broken" then
		lastId = "track_broken"
		Cues.play("Step")
	end
	return true
end

-- Tips ----------------------------------------------------------------------------------------------------------------

local advice = Advice.new()

-- The buildings that are there, by kind and floor. Looked at again only when something is built.
local function builtNow(preview: Preview.Preview): Advice.Built
	return places:of("levels", function(): Advice.Built
		local built: Advice.Built = {}
		preview:each(function(building)
			if building.id >= 0 then
				Advice.add(built, building.typeId, building.floor, building.tier)
			end
		end)
		return built
	end)
end

-- Whether nothing is asked of the player and nothing else is going on, so that a tip has their eye.
local function isQuiet(step: Steps.Step?, standingOn: number?): boolean
	return step == nil
		and standingOn ~= nil
		and Remembered.isLoaded()
		and Store.screen() == nil
		and not Store.buildActive()
		and Store.tip() == nil
		and Nudges.left() == 0
end

-- The one thing worth suggesting now, if any: a machine that holds a line up, or what Advice has. Never while the quest
-- card asks for something, but for the machine.
local function pickTip(now: number, plotIndex: number, preview: Preview.Preview, step: Steps.Step?): Advice.Want?
	local wants, done = Advice.wants({
		cash = Store.cash() - Orders.owed(),
		built = builtNow(preview),
		tiers = Store.tiers(),
		levels = Store.upgrades(),
		tracks = Store.tracks(),
		deepest = Store.deepestFloor(),
	})
	for _, key in done do
		if not Remembered.isTold(key) then
			Tips.done(key)
		end
	end
	local _, standingOn = Aim.standing()
	if standingOn then
		local held, kind = bottleneckNow(now, plotIndex, preview, standingOn)
		if held then
			-- One for each kind of machine, if the words name it.
			local name = if held == "bottleneck_more" then kind else nil
			table.insert(wants, 1, {
				words = held,
				key = if name then `{held}_{name}` else held,
				name = name,
				anytime = true,
			})
		end
	end
	return Advice.pick(advice, now, isQuiet(step, standingOn), wants, Tips.isOver)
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

-- What counts for a quest that asks for something to be sold, if it does.
local function wantedFor(goal: any): { string }?
	if goal.kind == "sell" then
		return { goal.item }
	elseif goal.kind ~= "sellTag" then
		return nil
	end
	local items: { string } = {}
	for _, item in Content.items :: { any } do
		if item.tags and table.find(item.tags, goal.tag) then
			table.insert(items, item.id)
		end
	end
	return items
end

-- The step that gets a quest going again whose count has stopped, if it takes one, with what it is about and what its words
-- are filled in with.
local function mendStep(
	now: number,
	plotIndex: number,
	preview: Preview.Preview,
	goal: any,
	wanted: { string }
): (Steps.Step?, Mend.Fix?, Values)
	local standingPlot, standingOn = Aim.standing()
	local unlocks = Store.unlocks()
	local isWanted: { [string]: boolean } = {}
	for _, item in wanted do
		isWanted[item] = true
	end
	isMendAsked = true
	local fix, earns = stalled:look(now, places.key, preview, wanted, function(): Stalled.Ask
		-- As the simulation has it: nothing that is still on its way.
		local built = Preview.new(preview.world, plotIndex)
		return {
			preview = built,
			options = {
				knows = function(recipeId: string): boolean
					return preview.world:hasRecipe(plotIndex, recipeId)
				end,
				has = function(typeId: string): boolean
					return unlocks[typeId] == true
				end,
				floors = Store.deepestFloor(),
				standing = standingOn,
				jams = preview.world:jams(plotIndex),
				carries = function(id: number): string?
					return preview.world:carries(plotIndex, id, isWanted)
				end,
			},
		}
	end, function(id: number, item: string?): boolean
		return preview.world:isJammed(plotIndex, id, item)
	end)
	if fix == nil then
		return nil, nil, {}
	end
	local order = Store.order()
	local backpack = Store.backpack()
	local price = if fix.pick then Quote.place(fix.pick, fix.floor, preview:owned()) else nil
	local step = Stalled.step(
		fix,
		{
			goal = goal,
			left = if order then math.max(order.goal - order.progress, 0) else 0,
			bag = backpack.count,
			bagSize = backpack.capacity,
			isBuilding = Store.buildActive(),
			price = if price and fix.path then price * (#fix.path - 1) else price,
			cash = Store.cash() - Orders.owed(),
			part = Store.buildPart(),
			standing = if standingPlot then standingOn else nil,
			earns = earns,
		} :: any
	)
	local values: Values = { layer = fix.floor }
	if fix.id == "set_tube" then
		values.channel = Settings.channel(fix.config or 0)
	elseif fix.item then
		values.item = Wording.item(fix.item)
	end
	return step, fix, values
end

local function update()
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
	-- Once, so that all of this is about the same buildings.
	places:look(builtKey(preview))
	local asked = askedBreak
	if asked and now < breakUntil and asked.plotIndex == plotIndex then
		places:unmark()
		Store.setGuide(lineFor("track_broken", nil, nil), nil)
		Pointer.show(brokenSpot(plotIndex, asked :: any))
		lineCell = { floor = asked.floor, x = asked.x, z = asked.z }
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
	local fix: Mend.Fix? = nil
	local wholeOnly = false
	local order = Store.order()
	if quest and order then
		stalled:count(now, `{Store.deepestFloor()} {Store.quest()}`, order.progress)
	end
	-- One press puts back what the quest's own steps would have them build by hand again.
	local rebuild = if quest then Rebuild.first() else "no"
	if rebuild == "wait" and not isScreenInTheWay() then
		-- What is on screen stays until then.
		return
	elseif rebuild == "yes" then
		step = Steps.rebuild()
	elseif quest and quest.steps and order then
		survey = surveyOf(preview)
		-- After a Recore, a goal for what a belt brings counts what the player carries too: the card's says which.
		local goal: any = table.clone(quest.goal)
		goal.by = order.by
		local lines = survey :: Flow.Survey
		-- Finding a place for a Forge tries every belt on the floor, so it is only done while a step needs one.
		local asksForge = table.find(quest.steps, "forge") ~= nil
			or (goal.id == "forge" and #lowerOf(preview, goal.id, goal.tier or 1) == 0)
		local forgeWanted = if asksForge then Flow.forgeWanted(factsOf(preview, lines), goal) else nil
		wholeOnly = forgeWanted == "whole"
		local forgeSpot: Flow.ForgeSpot?, isSearching = nil, false
		if forgeWanted then
			forgeSpot, isSearching = forgeAt(preview, wholeOnly)
			if isSearching and not isScreenInTheWay() then
				-- What is on screen stays until then.
				return
			end
		end
		local state = standing(preview, lines, goal, forgeSpot)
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

	-- Nothing more to do, as far as the quest's own steps go: that only holds while its count goes up.
	local wanted = if quest then wantedFor(quest.goal) else nil
	if wanted and Stalled.leads(step) and (geodes == nil or Store.unlocks().cracker == true) then
		local made, about, words = mendStep(now, plotIndex, preview, quest.goal, wanted)
		if made then
			step, fix, values = made, about, words
			floor = standingOn or FLOOR
		end
	end

	if quest and rebuild ~= "yes" then
		-- Nor is anyone told to buy by hand, later on, what another press gives back.
		local again = Rebuild.again({
			byHand = Steps.isByHand(step),
			at = now,
			change = `{Store.deepestFloor()} {Store.quest()} {places.key}`,
		})
		if again == "wait" and not isScreenInTheWay() then
			return
		elseif again == "yes" then
			step, fix, values = Steps.rebuild(), nil, {}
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
	if shown == step then
		shownValues, shownFix = values, fix
	end
	showTip(pickTip(now, plotIndex, preview, shown))
	if shown == nil then
		lastId = nil
		if isTracking and showBottleneck(plotIndex, preview) then
			return
		end
		clear()
	elseif isScreenInTheWay() then
		clear()
	else
		show(shown, plotIndex, floor, preview, survey, shownValues, geodes, wholeOnly, shownFix)
	end
end

local function refresh()
	isMendAsked = false
	update()
	if not isMendAsked then
		stalled:stop()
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

-- The cell on a line that the guide's line is about now, for what else would say the same: see play/StuckLine.
function Guide.line(): { floor: number, x: number, z: number }?
	return lineCell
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
	RunService.Heartbeat:Connect(function()
		-- Never both, so that a frame takes no more than that.
		if not places:run(SEARCH_SECONDS) then
			stalled:run(SEARCH_SECONDS)
		end
	end)
	FactoryView.sold:Connect(function(plotIndex: number, item: string)
		if plotIndex == Players.LocalPlayer:GetAttribute("PlotIndex") then
			stalled:sold(os.clock(), item, Orders.version)
		end
	end)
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
