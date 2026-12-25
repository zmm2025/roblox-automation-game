--!strict
--# selene: allow(mixed_table)
-- Says what something is, on one small card: whatever the player points at, taps, or has in hand. What it is about gets
-- a square of light round it at once (HoverMark), in and out of build mode, so which thing the card means is plain.
--
--   Building: the part in hand (what it's for, its rates and keys), or else the building picked or pointed at (its
--   name, Level and rates a minute). The part's card and a picked building's sit low on the left, clear of the HUD
--   (CardSpot); a building pointed at, with no part in hand, gets its card beside the pointer as outside build mode,
--   and it stays for the mouse in the same way, save with a tool on or in the middle of a drag.
--   Otherwise: a building, an item on a belt or an ore rock, pointed at with the mouse, tapped, or aimed at with a
--   gamepad. The card shows in the same frame, at the same place down and to the right of the pointer, and goes the
--   frame the pointer leaves. On a belt, the item nearest the pointer is picked and stays picked while the pointer
--   follows it (ItemPick). A tap's card stays a few seconds, and a tap elsewhere puts it away. A building of the
--   player's own that has Levels gets an Upgrade button on its card (see UpgradeOffer): a click, a tap, F or the
--   d-pad's right buys the next Level, with the same request as the Upgrade tool. The card stays while the mouse
--   is on its building or on it, waits while the mouse goes over to it, and goes at once when its building is
--   gone or the player is on another floor (CardStay).
--
-- Nothing here is hover-only: a tap does what pointing does.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Aim = require(script.Parent.Aim)
local BuildMode = require(script.Parent.BuildMode)
local CardSpot = require("../ui/CardSpot")
local CardStay = require(script.Parent.CardStay)
local Content = require(ReplicatedStorage.Shared.content.Content)
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local Facts = require(script.Parent.Facts)
local Hints = require("../input/Hints")
local HoverMark = require(script.Parent.HoverMark)
local Input = require("../input/Input")
local InspectCard = require("../ui/hud/InspectCard")
local ItemPick = require(script.Parent.ItemPick)
local Items = require(script.Parent.Parent.factory.Items)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local HudLayout = require("../ui/HudLayout")
local Lane = require("../ui/hud/Lane")
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local Orders = require(script.Parent.Orders)
local Placed = require("../ui/hud/Placed")
local Quote = require(script.Parent.Quote)
local ScalingRoot = require("../ui/components/ScalingRoot")
local SimDebugClient = require(script.Parent.Parent.sim.SimDebugClient)
local Store = require("../state/Store")
local Theme = require("../ui/Theme")
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local UpgradeOffer = require(script.Parent.UpgradeOffer)
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../ui/Viewport")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

local Inspect = {}

-- How long a card shown by a tap stays.
local TAP_SECONDS = 5
-- How near a ray an item that isn't on a belt has to be, in studs.
local ITEM_REACH = 1.4
-- How often the card's words are worked out again.
local REFRESH_SECONDS = 0.25

-- What the card is about.
type Subject = {
	key: string,
	make: () -> Facts.Card?,
	-- Where it is; nil for a card by the build bar.
	at: Vector3?,
	-- The building it is about, if it is one of the player's own.
	building: number?,
	-- Whether that building is gone, or on a floor the player has left.
	isLeft: (() -> boolean)?,
	-- The building again, for a drill, machine or generator, which can be paused: also while building.
	machine: number?,
	-- What gets the square of light round it: a building's cells, or an item on a belt by its plot and uid.
	cells: HoverMark.Cells?,
	item: { plotIndex: number, uid: number }?,
}

local card = Vide.source(nil :: Facts.Card?)
local offer = Vide.source(nil :: UpgradeOffer.Offer?)
-- Whether the machine the card is about is paused, or nil for no Pause button.
local paused = Vide.source(nil :: boolean?)
-- While building on a phone, the part card steps aside when there is no room for both it and a find or a reward in the
-- notices' column, or a banner, which matter more and are gone in a few seconds, or a picker's choices. A picked
-- building's does too where a notice over its picker, or the button that builds a floor again, leaves it only a place
-- over the build bar or other buttons.
local aside = Vide.source(false)
local frame: Frame? = nil

local shown: Subject? = nil
local tapped: Subject? = nil
local tappedAt = -math.huge
-- Where the tap was, in the viewport's pixels.
local tapPoint = Vector2.zero
local refreshedAt = 0
-- The item on a belt that is picked: see ItemPick.
local itemPick = ItemPick.new()
-- Where the card was put last outside build mode, and where the pointer was then, in design pixels: a card with a
-- button waits there while the pointer is on its way to it.
local lastSpot: CardSpot.Spot? = nil
local lastFrom: CardSpot.Point? = nil
-- Set while the card is kept up for the mouse on its way over to it, or on it.
local isHeld = false
-- The mouse's way from the building that the card is about to the card.
local way = CardStay.newWay()
-- Whether it was in the last frame.
local wasHeld = false
-- While building, whether the mouse can't reach the world through the card: see whileBuilding.
local solid = Vide.source(false)

-- The plot's speed for drills and machines, with what power adds.
local function speedOf(plotIndex: number): number
	local preview = Orders.preview()
	if preview == nil then
		return 1000
	end
	local world = preview.world
	local power = world:power(plotIndex)
	return world:speed(plotIndex) * (1000 + power) // 1000
end

local function nodeAt(floor: number, x: number, z: number): any?
	local def = Content.floors[floor]
	for _, node in (if def then def.nodes else {}) :: { any } do
		if x >= node.x and x < node.x + Content.nodeSize and z >= node.z and z < node.z + Content.nodeSize then
			return node
		end
	end
	return nil
end

local function isCore(x: number, z: number): boolean
	local core = Content.core
	return x >= core.x and x < core.x + core.width and z >= core.z and z < core.z + core.depth
end

local function buildingSubject(id: number): Subject?
	local preview = Orders.preview()
	local building = if preview then preview:building(id) else nil
	if preview == nil or building == nil then
		return nil
	end
	local plotIndex = preview.plotIndex
	local width, depth = Kinds.size(building.typeId, building.rot)
	local at = WorldConfig.cellToWorld(
		plotIndex,
		building.floor,
		building.x + (width - 1) / 2,
		building.z + (depth - 1) / 2
	).Position
	local kind = Kinds.of[building.typeId]
	local isMachine = kind == "drill" or kind == "machine" or kind == "generator"
	return {
		key = `building {id}`,
		at = at,
		building = id,
		isLeft = function(): boolean
			local now = Orders.preview()
			return CardStay.isLeft(building, plotIndex, if now then now:building(id) else nil, Aim.standing())
		end,
		machine = if id > 0 and isMachine then id else nil,
		cells = {
			plotIndex = plotIndex,
			floor = building.floor,
			x = building.x,
			z = building.z,
			width = width,
			depth = depth,
		},
		item = nil,
		make = function(): Facts.Card?
			local now = Orders.preview()
			local here = if now then now:building(id) else nil
			if now == nil or here == nil then
				return nil
			end
			local node = nodeAt(here.floor, here.x, here.z)
			return Facts.building({
				typeId = here.typeId,
				tier = here.tier,
				speed = speedOf(plotIndex),
				making = if id > 0 then now.world:making(plotIndex, id) else nil,
				digs = if node then node.item else nil,
				rich = if node then node.rich == true else nil,
			})
		end,
	}
end

local function coreSubject(plotIndex: number, floor: number): Subject
	local core = Content.core
	local at = WorldConfig.cellToWorld(plotIndex, floor, core.x + (core.width - 1) / 2, core.z + (core.depth - 1) / 2).Position
		+ Vector3.yAxis * 6
	return {
		key = `core {floor}`,
		at = at,
		building = nil,
		cells = { plotIndex = plotIndex, floor = floor, x = core.x, z = core.z, width = core.width, depth = core.depth },
		item = nil,
		make = function(): Facts.Card?
			return Facts.building({ typeId = "core", tier = 1, speed = 1000 })
		end,
	}
end

-- `uid` is the item's on its plot, when it is on a belt and picked by ItemPick.
local function itemSubject(itemId: string, variantId: string, at: Vector3, plotIndex: number?, uid: number?): Subject
	return {
		key = if uid then `item {plotIndex} {uid}` else `item {itemId} {variantId}`,
		at = at,
		building = nil,
		cells = nil,
		item = if plotIndex and uid then { plotIndex = plotIndex, uid = uid } else nil,
		make = function(): Facts.Card?
			return Facts.item(itemId, variantId)
		end,
	}
end

local function rockSubject(plotIndex: number, floor: number, node: any): Subject
	local at = WorldConfig.cellToWorld(plotIndex, floor, node.x + 0.5, node.z + 0.5).Position + Vector3.yAxis * 4
	return {
		key = `rock {floor} {node.x} {node.z}`,
		at = at,
		building = nil,
		cells = {
			plotIndex = plotIndex,
			floor = floor,
			x = node.x,
			z = node.z,
			width = Content.nodeSize,
			depth = Content.nodeSize,
		},
		item = nil,
		make = function(): Facts.Card?
			return Facts.rock(node.item, node.rich == true)
		end,
	}
end

-- The item on a belt that the pointer picks, where the ray meets a belt: see ItemPick. Picking nothing off a belt.
local function beltItem(plotIndex: number, ray: Ray, hitAlong: number, onBelt: boolean, point: Vector2): Subject?
	local cell = WorldConfig.CELL
	local hit = ray.Origin + ray.Direction * hitAlong
	local away: number? = nil
	local picked = itemPick.uid
	if picked and onBelt then
		local _, _, pickedAt = Items.info(plotIndex, picked)
		if pickedAt then
			away = Vector3.new(pickedAt.X - hit.X, 0, pickedAt.Z - hit.Z).Magnitude / cell
		end
	end
	local nearest = if onBelt then Items.nearestAt(plotIndex, hit, ItemPick.REACH * cell) else nil
	local uid = ItemPick.step(itemPick, {
		now = os.clock(),
		point = { x = point.X, y = point.Y },
		onBelt = onBelt,
		pickedAway = away,
		nearest = nearest,
	})
	if uid == nil then
		return nil
	end
	local itemId, variantId, at = Items.info(plotIndex, uid)
	if itemId == nil or variantId == nil or at == nil then
		return nil
	end
	return itemSubject(itemId, variantId, at, plotIndex, uid)
end

-- What a ray points at: on a belt, the item nearest the pointer on it (ItemPick); else an item in front of what the ray
-- meets, a building, the Core, or a rock. `point` is where the pointer is on the screen.
local function along(ray: Ray, point: Vector2): Subject?
	local plotIndex, floor = Aim.standing()
	local id, hitAlong = nil, math.huge
	local began = FrameProbe.mark()
	if plotIndex and floor then
		id, hitAlong = FactoryView.buildingFromRay(plotIndex, floor, ray)
	end
	FrameProbe.add("build.Inspect/pick/buildings", began)
	local preview = Orders.preview()
	local hitBuilding = if preview and id then preview:building(id) else nil
	local onBelt = hitBuilding ~= nil and Upgrades.isLane(hitBuilding.typeId)
	if plotIndex then
		began = FrameProbe.mark()
		local onItem = beltItem(plotIndex, ray, hitAlong, onBelt, point)
		FrameProbe.add("build.Inspect/pick/belt", began)
		if onItem then
			return onItem
		end
	end
	-- An item wins when it is in front of the building the ray meets, not when it is hidden behind it.
	began = FrameProbe.mark()
	local itemId, variantId, itemAt = Items.nearestTo(ray, ITEM_REACH)
	FrameProbe.add("build.Inspect/pick/items", began)
	if itemId and variantId and itemAt then
		local itemAlong = (itemAt - ray.Origin):Dot(ray.Direction) / ray.Direction:Dot(ray.Direction)
		if itemAlong <= hitAlong then
			return itemSubject(itemId, variantId, itemAt, nil, nil)
		end
	end
	if plotIndex == nil or floor == nil then
		return nil
	end
	if id then
		return buildingSubject(id)
	end
	local x, z = Aim.cell(plotIndex, floor, ray)
	if x == nil or z == nil then
		return nil
	end
	x, z = x // 1, z // 1
	if isCore(x, z) then
		return coreSubject(plotIndex, floor)
	end
	local node = nodeAt(floor, x, z)
	return if node then rockSubject(plotIndex, floor, node) else nil
end

-- Whether a point, in the viewport's pixels, is on the card. Where there was no room for the card but over the pointer,
-- only its buttons count, so that it doesn't come between the mouse and the world.
local function isOnCard(point: Vector2): boolean
	local shownFrame = frame
	local gui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if shownFrame == nil or gui == nil or not shownFrame.Visible then
		return false
	end
	local at = point - GuiService:GetGuiInset()
	for _, object in gui:GetGuiObjectsAtPosition(at.X, at.Y) do
		if object == shownFrame or object:IsDescendantOf(shownFrame) then
			if lastSpot == nil or not lastSpot.over or object:IsA("GuiButton") then
				return true
			end
		end
	end
	return false
end

-- The pointer outside build mode, in the viewport's pixels: the mouse, a gamepad's aim at the middle, or the last tap.
local function pointer(): Vector2
	local mode = Store.inputMode()
	if mode == "mouse" then
		return Aim.mouse()
	elseif mode == "gamepad" then
		return Aim.centre()
	end
	return tapPoint
end

-- A point in the viewport's pixels, in the card's design pixels.
local function design(point: Vector2): CardSpot.Point
	local shownFrame = frame :: Frame
	local root = shownFrame.Parent :: GuiObject
	local at = (point - GuiService:GetGuiInset() - root.AbsolutePosition) / Viewport.scale()
	return { x = at.X, y = at.Y }
end

-- Whether the card waits for a mouse on its way over from what the card is about: see CardStay.waits.
local function waits(now: number, point: Vector2): boolean
	if frame == nil or lastSpot == nil or lastFrom == nil then
		return false
	end
	local scale = Viewport.scale()
	local size = { x = (frame :: Frame).AbsoluteSize.X / scale, y = (frame :: Frame).AbsoluteSize.Y / scale }
	local at = design(point)
	return CardSpot.onTheWay(at, lastFrom, lastSpot, size)
		and CardStay.waits(way, now, CardSpot.away(at, lastSpot, size))
end

-- Whether a point is on a building of the player's own, whatever item is in front of it, and not on the HUD over it.
local function isOnBuilding(point: Vector2, id: number): boolean
	local plotIndex, floor = Aim.standing()
	return plotIndex ~= nil
		and floor ~= nil
		and FactoryView.buildingFromRay(plotIndex, floor, Aim.ray(point)) == id
		and not Aim.isOverUi(point)
end

-- Why the card stays for the mouse: it is on the card's building, on the card, or on its way from one to the other.
type Stay = "building" | "card" | "way"

-- Whether the card that is up, one with a button, stays for a mouse at `point`: see CardStay.
local function stays(now: number, point: Vector2): Stay?
	local subject = shown
	local id = if subject then subject.building or subject.machine else nil
	if subject == nil or subject.at == nil or id == nil or (offer() == nil and paused() == nil) then
		return nil
	elseif subject.isLeft and subject.isLeft() then
		return nil
	end
	local onCard = isOnCard(point)
	-- Building, the world comes first where the card lies over its own building, until the mouse has gone to the card.
	local isBuilding = Store.buildActive()
	if onCard and (wasHeld or not isBuilding) then
		return "card"
	elseif if isBuilding then BuildMode.pointed() == id else isOnBuilding(point, id) then
		CardStay.onBuilding(way, now)
		return "building"
	elseif onCard then
		return "card"
	end
	return if waits(now, point) then "way" else nil
end

-- While building: the part in hand, else the building picked, else the one pointed at. And what gets the square of light:
-- that, or the building the mouse passes over on its way to the card, as that is the one a click would be for.
local function whileBuilding(now: number): (Subject?, Subject?)
	local part = Store.buildPart()
	if part then
		return {
			key = `part {part}`,
			at = nil,
			building = nil,
			cells = nil,
			item = nil,
			make = function(): Facts.Card?
				local plotIndex = Aim.standing()
				local preview = Orders.preview()
				local guide = Store.guide()
				return Facts.part({
					typeId = part,
					tier = Quote.tierFor(
						{ buildings = Store.unlocks(), tiers = Store.tiers(), levels = Store.upgrades() },
						part
					),
					speed = if plotIndex then speedOf(plotIndex) else 1000,
					asked = guide ~= nil and guide.part == part,
					input = Store.inputMode(),
					hasRecipe = if preview and plotIndex
						then function(recipeId: string): boolean
							return preview.world:hasRecipe(plotIndex, recipeId)
						end
						else nil,
				})
			end,
		}
	end
	local target = Store.buildTarget()
	if target == nil and Store.buildCarry() ~= nil then
		-- A building being moved is in hand too.
		return nil, nil
	end
	local pointed = BuildMode.pointed()
	local id = if target then target.id else pointed
	local stay: Stay? = nil
	-- With a tool on, or in a drag, the mouse is at work on the world, and the card mustn't get in its way.
	local isAtWork = Store.buildTool() ~= "place" or BuildMode.isDragging()
	if target == nil and Store.inputMode() == "mouse" and not isAtWork then
		stay = stays(now, pointer())
		if stay and shown then
			id = shown.machine
			isHeld = stay ~= "building"
		end
	end
	local subject = if id then buildingSubject(id) else nil
	if subject then
		if subject.isLeft and subject.isLeft() then
			-- The player has changed floor: the toolbar lets go of it too.
			if target then
				Store.buildTarget(nil)
			end
			return nil, nil
		end
		if target then
			-- A building picked stays docked low on the left, as the part card does.
			subject.at = nil
			local make = subject.make
			subject.make = function(): Facts.Card?
				local says = make()
				-- On a phone, the picker of a Sorter's or a Cargo Tube's choices leaves room for the name and one line.
				return if says and Viewport.compact() and Placed.pickerKind() then Facts.brief(says) else says
			end
		end
		-- Pointed at, it sits beside the pointer, as outside build mode. The tools are how a building is upgraded while
		-- building.
		subject.building = nil
		if target == nil and stay == nil then
			CardStay.onBuilding(way, now)
		end
	end
	return subject, if stay == "way" and pointed then buildingSubject(pointed) else subject
end

-- What the Upgrade button on a building's card offers now.
local function offerFor(id: number): UpgradeOffer.Offer?
	local preview = Orders.preview()
	local building = if preview and id > 0 then preview:building(id) else nil
	if building == nil then
		return nil
	end
	local unlocks = { buildings = Store.unlocks(), tiers = Store.tiers(), levels = Store.upgrades() }
	return UpgradeOffer.of({
		typeId = building.typeId,
		tier = building.tier,
		levels = #Kinds.def[building.typeId].tiers,
		price = Quote.upgrade(building),
		nextUnlocked = Quote.isUnlocked(unlocks, building.typeId, building.tier + 1),
		cash = Store.cash() - Orders.owed(),
	})
end

-- Outside build mode: what the mouse is on, or a gamepad aims at, or the player tapped. At once, with no wait.
local function pointedAt(now: number): Subject?
	if tapped and tapped.isLeft and tapped.isLeft() then
		tapped = nil
	end
	if tapped and now - tappedAt < TAP_SECONDS then
		if tapped.item then
			-- A tapped item stays picked as it moves along.
			local itemId, variantId, at = Items.info(tapped.item.plotIndex, tapped.item.uid)
			if itemId == nil or variantId == nil or at == nil then
				tapped = nil
				return nil
			end
			tapped.at = at
		end
		return tapped
	end
	tapped = nil
	local mode = Store.inputMode()
	if mode == "touch" then
		return nil
	end
	local point = pointer()
	local stay = if mode == "mouse" then stays(now, point) else nil
	local id = if stay and shown then shown.building or shown.machine else nil
	if id then
		isHeld = stay ~= "building"
		-- Made afresh, as build mode's card, which may have been up until now, has no Upgrade button.
		return buildingSubject(id)
	end
	local began = FrameProbe.mark()
	local overUi = mode == "mouse" and Aim.isOverUi(point)
	FrameProbe.add("build.Inspect/pick/ui", began)
	if overUi then
		return nil
	end
	local found = along(Aim.ray(point), point)
	if found and found.building then
		CardStay.onBuilding(way, now)
	end
	return found
end

-- Where the HUD is now, for the card to keep clear of.
local function hudNow(): CardSpot.Hud
	local size = Viewport.size()
	local compact = Viewport.compact()
	local lane = if compact then Lane.COMPACT else Lane.REGULAR
	local jump = Viewport.jumpButton()
	local newCard = Lane.newCard(size, compact)
	local jumpRect = if jump
		then { left = jump.left, top = jump.top, right = jump.left + jump.width, bottom = jump.top + jump.height }
		else nil
	local extra = {}
	for _, one in { newCard, Placed.rebuild() } :: { CardSpot.Rect? } do
		if one then
			table.insert(extra, one)
		end
	end
	-- The hammer, or Done by touch, and what is round it.
	for _, button in
		HudLayout.cornerButtons({
			compact = compact,
			width = size.X,
			height = size.Y,
			building = Store.buildActive(),
			touch = Store.inputMode() == "touch",
			jump = jumpRect,
			holding = Hints.isHolding(),
		})
	do
		table.insert(extra, button)
	end
	return {
		placed = Placed.now(),
		screen = { x = size.X, y = size.Y },
		compact = compact,
		laneWidth = lane.width,
		jump = jumpRect,
		extra = extra,
		picker = Placed.picker(),
		arrow = Placed.arrow,
	}
end

-- How many of a line's ghosts the card looks at.
local MOST_GHOSTS = 40

-- Where the ghosts are on the screen, in design pixels, for the card to keep clear of on a phone; nil when there are
-- none, or none in front of the camera. Each ghost's footprint runs from its cell over its width and depth.
local function ghostArea(): CardSpot.Rect?
	local plotIndex = Aim.standing()
	local ghosts = BuildMode.ghosts()
	if plotIndex == nil or #ghosts == 0 then
		return nil
	end
	local camera = workspace.CurrentCamera
	local area: CardSpot.Rect? = nil
	local half = WorldConfig.CELL / 2
	local height = WorldConfig.CELL * 1.5
	for index = 1, math.min(#ghosts, MOST_GHOSTS) do
		local ghost = ghosts[index]
		local def = Lookup.buildings[ghost.typeId]
		-- Turned or not, the footprint is within this many cells each way.
		local reach = if def then math.max(def.width, def.depth) else 1
		local anchor = WorldConfig.cellToWorld(plotIndex, ghost.floor, ghost.x, ghost.z)
		for _, x in { -half, (reach - 1) * WorldConfig.CELL + half } do
			for _, z in { -half, (reach - 1) * WorldConfig.CELL + half } do
				local cell = (anchor * CFrame.new(x, 0, z)).Position
				for _, y in { 0, height } do
					local seen = camera:WorldToViewportPoint(cell + Vector3.new(0, y, 0))
					if seen.Z > 0 then
						local at = design(Vector2.new(seen.X, seen.Y))
						local now = area or { left = at.x, top = at.y, right = at.x, bottom = at.y }
						area = {
							left = math.min(now.left, at.x),
							top = math.min(now.top, at.y),
							right = math.max(now.right, at.x),
							bottom = math.max(now.bottom, at.y),
						}
					end
				end
			end
		end
	end
	return area
end

-- In design pixels, like the HUD: the card is in a ScalingRoot of its own. `held` keeps it where it is, while the mouse
-- is on its way over to it.
local function place(subject: Subject, held: boolean)
	local shownFrame = frame :: Frame
	local scale = Viewport.scale()
	local size = { x = shownFrame.AbsoluteSize.X / scale, y = shownFrame.AbsoluteSize.Y / scale }
	local hud = hudNow()
	local spot
	if subject.at == nil then
		-- Low on the left, clear of the ghost it is about in the middle.
		spot = CardSpot.building(hud, size, if hud.compact then ghostArea() else nil)
		lastSpot, lastFrom = nil, nil
		local over = spot.over == true
		if hud.compact then
			local at = { left = spot.left, top = spot.top, right = spot.left + size.x, bottom = spot.top + size.y }
			local banner = if Store.banner() then hud.placed.banner else nil
			local rebuild = Placed.rebuild()
			-- With the longest goals on the quest cards, the button that builds a floor again leaves a tall card only a
			-- place over the build bar.
			local bar = if rebuild then hud.placed.bar else nil
			for _, one in
				{ Lane.newCard(Viewport.size(), true), banner, hud.picker, rebuild, bar } :: { CardSpot.Rect? }
			do
				over = over or (one ~= nil and HudLayout.overlaps(at, one))
			end
		end
		if aside() ~= over then
			aside(over)
		end
	elseif held and lastSpot then
		spot = lastSpot
	else
		local from = design(pointer())
		if Store.inputMode() == "touch" and subject.at then
			-- By the thing tapped, as the camera moves.
			local viewport = workspace.CurrentCamera:WorldToViewportPoint(subject.at)
			from = design(Vector2.new(viewport.X, viewport.Y))
		end
		spot = CardSpot.pointer(hud, size, from)
		lastSpot, lastFrom = spot, from
	end
	if subject.at ~= nil and aside() then
		aside(false)
	end
	-- For the guide's arrows, which keep clear of the card by the build bar, but not of one that follows the pointer.
	Placed.card = if subject.at == nil and not aside()
		then { left = spot.left, top = spot.top, right = spot.left + size.x, bottom = spot.top + size.y }
		else nil
	-- The card hangs from its bottom-left corner.
	shownFrame.Position = UDim2.fromOffset(spot.left, spot.top + size.y)
end

-- The Pause button on the card that is up.
local function togglePause()
	local id = if shown then shown.machine else nil
	local now = if id then Orders.togglePause(id) else nil
	if now ~= nil then
		-- Shows the new state at once.
		paused(now)
		refreshedAt = os.clock()
		if tapped and shown and tapped.key == shown.key then
			tappedAt = os.clock()
		end
	end
end

-- The square of light round what the card is about, in the same frame.
local function mark(subject: Subject?)
	if subject and subject.item then
		local _, _, at = Items.info(subject.item.plotIndex, subject.item.uid)
		if at then
			HoverMark.item(at)
			return
		end
	elseif subject and subject.cells then
		local cells = subject.cells
		local model = if subject.building then FactoryView.buildingModel(cells.plotIndex, subject.building) else nil
		HoverMark.cells(cells, model)
		return
	end
	HoverMark.hide()
end

local function isSameOffer(a: UpgradeOffer.Offer, b: UpgradeOffer.Offer): boolean
	return a.state == b.state and a.price == b.price and a.level == b.level and a.gives == b.gives and a.why == b.why
end

local function frameStep()
	local now = os.clock()
	local subject: Subject? = nil
	local lit: Subject? = nil
	local screen = Store.screen()
	isHeld = false
	local began = FrameProbe.mark()
	if Store.buildActive() then
		tapped = nil
		if screen == nil then
			subject, lit = whileBuilding(now)
		end
	elseif screen == nil and not Store.hudAway() then
		subject = pointedAt(now)
		lit = subject
	end
	wasHeld = isHeld
	-- A click on a building's card is never for what is under it: it is the card's own, as on the rest of the HUD.
	solid(Store.buildActive() and subject ~= nil and (Store.buildTarget() ~= nil or (isHeld and isOnCard(pointer()))))
	FrameProbe.add("build.Inspect/pick", began)
	-- In build mode, only what is pointed at or picked gets the square: a part in hand has its ghost.
	began = FrameProbe.mark()
	mark(if lit and (lit.at ~= nil or lit.cells ~= nil) and Store.buildPart() == nil then lit else nil)
	FrameProbe.add("build.Inspect/mark", began)
	if subject == nil then
		Placed.card = nil
		if shown then
			shown = nil
			card(nil)
			offer(nil)
			paused(nil)
		end
		lastSpot, lastFrom = nil, nil
		return
	end
	began = FrameProbe.mark()
	-- Into build mode and out of it, the same building's card loses its Upgrade button or gets it back.
	local isNew = shown == nil or shown.key ~= subject.key or shown.building ~= subject.building
	if isNew or now - refreshedAt > REFRESH_SECONDS then
		refreshedAt = now
		local says = subject.make()
		if not Facts.same(says, card()) then
			card(says)
		end
		local id = subject.building
		local fresh = if id then offerFor(id) else nil
		if fresh == nil or offer() == nil or not isSameOffer(fresh, offer() :: UpgradeOffer.Offer) then
			offer(fresh)
		end
		paused(if subject.machine then Orders.isPaused(subject.machine) else nil)
	end
	FrameProbe.add("build.Inspect/card", began)
	shown = subject
	began = FrameProbe.mark()
	place(subject, isHeld)
	FrameProbe.add("build.Inspect/place", began)
end

-- The Upgrade button on the card that is up: the same request as the Upgrade tool. Says whether there was one.
local function upgradeShown(): boolean
	local subject = shown
	local id = if subject then subject.building else nil
	if id == nil or offer() == nil or Store.buildActive() then
		return false
	end
	BuildMode.buyUpgrade(id)
	-- The card stays up to show the next Level, a tap's card for as long again.
	refreshedAt = 0
	if tapped and subject and tapped.key == subject.key then
		tappedAt = os.clock()
	end
	return true
end

-- A tap on the world outside build mode says what was tapped.
local function onTap(positions: { Vector2 }, isTaken: boolean)
	if isTaken or Store.buildActive() or Store.screen() ~= nil or #positions == 0 then
		return
	end
	local point = positions[1] + GuiService:GetGuiInset()
	tapPoint = point
	-- A tap picks afresh, as a new look would.
	itemPick = ItemPick.new()
	local found = along(Aim.ray(point), point)
	if found and tapped and tapped.key == found.key then
		-- A second tap on the same thing puts it away.
		tapped = nil
	else
		tapped = found
		tappedAt = os.clock()
	end
end

function Inspect.start()
	Vide.mount(function()
		frame = InspectCard(card, offer, function()
			upgradeShown()
		end, paused, togglePause, aside, solid)
		return ScalingRoot({ name = "Inspect", zIndex = Theme.zIndex.overlay, frame })
	end, Players.LocalPlayer:WaitForChild("PlayerGui"))
	UserInputService.TouchTapInWorld:Connect(function(position, isTaken)
		onTap({ position }, isTaken)
	end)
	RunService.PreRender:Connect(FrameProbe.wrap("build.Inspect", frameStep))
	-- For Studio captures of a tap's card: a tap at a point in the viewport's pixels.
	SimDebugClient.add("tap", function(x: number, y: number)
		onTap({ Vector2.new(x, y) - GuiService:GetGuiInset() }, false)
	end)
	-- F, or the d-pad's right, outside build mode: the card's Upgrade button while one is up, else into build mode with
	-- the Upgrade tool on.
	Input.onPressed("UpgradeHere", function()
		if not upgradeShown() then
			BuildMode.upgradeHere()
		end
	end)
	-- The d-pad's left, outside build mode: the card's Pause button while one is up.
	Input.onPressed("PauseHere", function()
		if not Store.buildActive() and Store.screen() == nil then
			togglePause()
		end
	end)
end

return Inspect
