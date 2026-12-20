--!strict
--# selene: allow(mixed_table)
-- Says what something is, on one small card: whatever the player points at, taps, or has in hand.
--
--   Building: the part in hand (what it's for, where it goes, its rates and keys), or else the building picked or
--   pointed at (its name, Level and rates a minute). The card sits low on the left, where the menu was.
--   Otherwise: a building, an item on a belt or an ore rock, pointed at with the mouse for a moment, tapped, or aimed at
--   with a gamepad for a moment. The card sits beside it, and goes when the player points away, or a few seconds after
--   a tap. A building of the player's own that has Levels gets an Upgrade button on its card (see UpgradeOffer): a
--   click, a tap, F or the d-pad's right buys the next Level, with the same request as the Upgrade tool. The card stays
--   while the mouse goes over to it and rests on it.
--
-- Either way it keeps clear of the HUD: see CardSpot.
--
-- Nothing here is hover-only: a tap does what pointing does.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Aim = require(script.Parent.Aim)
local BuildClient = require(script.Parent.Parent.sim.BuildClient)
local CardSpot = require("../ui/CardSpot")
local BuildMode = require(script.Parent.BuildMode)
local Content = require(ReplicatedStorage.Shared.content.Content)
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local Facts = require(script.Parent.Facts)
local Input = require("../input/Input")
local InspectCard = require("../ui/hud/InspectCard")
local Items = require(script.Parent.Parent.factory.Items)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Lane = require("../ui/hud/Lane")
local Orders = require(script.Parent.Orders)
local Placed = require("../ui/hud/Placed")
local Quote = require(script.Parent.Quote)
local ScalingRoot = require("../ui/components/ScalingRoot")
local Store = require("../state/Store")
local Theme = require("../ui/Theme")
local UpgradeOffer = require(script.Parent.UpgradeOffer)
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../ui/Viewport")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Inspect = {}

-- How long the mouse or a gamepad's aim has to rest on something before the card shows, outside build mode.
local REST_SECONDS = 0.25
-- How long a card shown by a tap stays.
local TAP_SECONDS = 5
-- How near a ray an item on a belt has to be, in studs.
local ITEM_REACH = 1.4
-- How often the card's words are worked out again.
local REFRESH_SECONDS = 0.25
-- How long a card with an Upgrade button stays once the mouse is off what it is about, so the mouse can get to it.
local REACH_SECONDS = 0.6

-- What the card is about.
type Subject = {
	key: string,
	make: () -> Facts.Card?,
	-- Where it is, for a card beside it; nil for a card by the build bar.
	at: Vector3?,
	-- The building it is about, if it is one of the player's own.
	building: number?,
	-- The same, for a drill, machine or generator, which can be paused: also while building.
	machine: number?,
}

local card = Vide.source(nil :: Facts.Card?)
local offer = Vide.source(nil :: UpgradeOffer.Offer?)
-- Whether the machine the card is about is paused, or nil for no Pause button.
local paused = Vide.source(nil :: boolean?)
-- When the mouse was last on what the card shown is about, or on the card.
local onShownAt = -math.huge
local frame: Frame? = nil

local shown: Subject? = nil
local candidate: Subject? = nil
local candidateSince = 0
local tapped: Subject? = nil
local tappedAt = -math.huge
local refreshedAt = 0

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
		machine = if id > 0 and isMachine then id else nil,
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
		make = function(): Facts.Card?
			return Facts.building({ typeId = "core", tier = 1, speed = 1000 })
		end,
	}
end

local function itemSubject(itemId: string, variantId: string, at: Vector3): Subject
	return {
		key = `item {itemId} {variantId}`,
		at = at,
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
		make = function(): Facts.Card?
			return Facts.rock(node.item, node.rich == true)
		end,
	}
end

-- What a ray points at: an item on a belt, unless a building is in front of it, else a building, the Core, or a rock.
local function along(ray: Ray): Subject?
	local plotIndex, floor = Aim.standing()
	local id, hitAlong = nil, math.huge
	if plotIndex and floor then
		id, hitAlong = FactoryView.buildingFromRay(plotIndex, floor, ray)
	end
	-- An item wins when it is in front of the building the ray meets, not when it is hidden behind it.
	local itemId, variantId, itemAt = Items.nearestTo(ray, ITEM_REACH)
	if itemId and variantId and itemAt then
		local itemAlong = (itemAt - ray.Origin):Dot(ray.Direction) / ray.Direction:Dot(ray.Direction)
		if itemAlong <= hitAlong then
			return itemSubject(itemId, variantId, itemAt)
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

-- While building: the part in hand, else the building picked, else the one pointed at.
local function whileBuilding(): Subject?
	local part = Store.buildPart()
	if part then
		return {
			key = `part {part}`,
			at = nil,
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
	local id = if target then target.id else BuildMode.pointed()
	local subject = if id then buildingSubject(id) else nil
	if subject then
		subject.at = nil
		-- The tools are how a building is upgraded while building.
		subject.building = nil
	end
	return subject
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

-- Whether a point, in the viewport's pixels, is on the card.
local function isOnCard(point: Vector2): boolean
	local shownFrame = frame
	local gui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if shownFrame == nil or gui == nil or not shownFrame.Visible then
		return false
	end
	local at = point - GuiService:GetGuiInset()
	for _, object in gui:GetGuiObjectsAtPosition(at.X, at.Y) do
		if object == shownFrame or object:IsDescendantOf(shownFrame) then
			return true
		end
	end
	return false
end

-- Outside build mode: what the mouse rests on, or a gamepad aims at, or the player tapped.
local function pointedAt(now: number): Subject?
	if tapped and now - tappedAt < TAP_SECONDS then
		return tapped
	end
	tapped = nil
	local mode = Store.inputMode()
	if mode == "touch" then
		return nil
	end
	local point = if mode == "mouse" then Aim.mouse() else Aim.centre()
	-- A card with a button stays while the mouse is on it, and for a moment while the mouse goes over to it.
	local hasButton = shown ~= nil and (offer() ~= nil or paused() ~= nil)
	if mode == "mouse" and hasButton and isOnCard(point) then
		onShownAt = now
		return shown
	end
	if mode == "mouse" and Aim.isOverUi(point) then
		candidate = nil
		return if hasButton and now - onShownAt < REACH_SECONDS then shown else nil
	end
	local found = along(Aim.ray(point))
	if found == nil or candidate == nil or candidate.key ~= found.key then
		candidate = found
		candidateSince = now
	elseif candidate then
		-- Keep where the newest look found it, for an item that moves.
		candidate.at = found.at
	end
	if candidate and (now - candidateSince >= REST_SECONDS or (shown and shown.key == candidate.key)) then
		if shown and candidate.key == shown.key then
			onShownAt = now
		end
		return candidate
	end
	if mode == "mouse" and hasButton and now - onShownAt < REACH_SECONDS then
		return shown
	end
	return nil
end

-- Where the HUD is now, for the card to keep clear of.
local function hudNow(): CardSpot.Hud
	local size = Viewport.size()
	local compact = Viewport.compact()
	local lane = if compact then Lane.COMPACT else Lane.REGULAR
	local jump = Viewport.jumpButton()
	local newCard = Lane.newCard(size, compact)
	return {
		placed = Placed.now(),
		screen = { x = size.X, y = size.Y },
		compact = compact,
		laneWidth = lane.width,
		jump = if jump
			then { left = jump.left, top = jump.top, right = jump.left + jump.width, bottom = jump.top + jump.height }
			else nil,
		extra = if newCard then { newCard } else nil,
	}
end

-- In design pixels, like the HUD: the card is in a ScalingRoot of its own.
local function place(subject: Subject)
	local shownFrame = frame :: Frame
	local scale = Viewport.scale()
	local size = { x = shownFrame.AbsoluteSize.X / scale, y = shownFrame.AbsoluteSize.Y / scale }
	local hud = hudNow()
	local spot
	local at = subject.at
	if at == nil then
		-- Low on the left, clear of the ghost it is about in the middle.
		spot = CardSpot.building(hud, size)
	else
		local viewport = workspace.CurrentCamera:WorldToViewportPoint(at)
		local root = shownFrame.Parent :: GuiObject
		local point = (Vector2.new(viewport.X, viewport.Y) - GuiService:GetGuiInset() - root.AbsolutePosition) / scale
		spot = CardSpot.beside(hud, size, { x = point.X, y = point.Y })
	end
	-- The card hangs from its bottom-left corner, so that it grows upwards.
	shownFrame.Position = UDim2.fromOffset(spot.left, spot.top + size.y)
end

-- Whether a machine of the player's own is paused, or nil when it isn't one.
local function pausedOf(id: number?): boolean?
	local preview = Orders.preview()
	local building = if preview and id then preview.world:building(preview.plotIndex, id) else nil
	return if building then building.paused else nil
end

-- The Pause button on the card that is up.
local function togglePause()
	local id = if shown then shown.machine else nil
	local now = pausedOf(id)
	if id and now ~= nil then
		BuildClient.pause(id, not now)
		-- Shows the new state at once, and again once the server has it.
		paused(not now)
		refreshedAt = os.clock()
		if tapped and shown and tapped.key == shown.key then
			tappedAt = os.clock()
		end
	end
end

local function isSameOffer(a: UpgradeOffer.Offer, b: UpgradeOffer.Offer): boolean
	return a.state == b.state and a.price == b.price and a.level == b.level and a.gives == b.gives and a.why == b.why
end

local function frameStep()
	local now = os.clock()
	local subject: Subject? = nil
	local screen = Store.screen()
	if Store.buildActive() then
		tapped = nil
		candidate = nil
		if screen == nil then
			subject = whileBuilding()
		end
	elseif screen == nil and Store.cinematic() == nil then
		subject = pointedAt(now)
	end
	if subject == nil then
		if shown then
			shown = nil
			card(nil)
			offer(nil)
			paused(nil)
		end
		return
	end
	if shown == nil or shown.key ~= subject.key then
		onShownAt = now
	end
	if shown == nil or shown.key ~= subject.key or now - refreshedAt > REFRESH_SECONDS then
		refreshedAt = now
		card(subject.make())
		local id = subject.building
		local fresh = if id then offerFor(id) else nil
		if fresh == nil or offer() == nil or not isSameOffer(fresh, offer() :: UpgradeOffer.Offer) then
			offer(fresh)
		end
		paused(pausedOf(subject.machine))
	end
	shown = subject
	place(subject)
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
	local found = along(Aim.ray(point))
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
		end, paused, togglePause)
		return ScalingRoot({ name = "Inspect", zIndex = Theme.zIndex.overlay, frame })
	end, Players.LocalPlayer:WaitForChild("PlayerGui"))
	UserInputService.TouchTapInWorld:Connect(function(position, isTaken)
		onTap({ position }, isTaken)
	end)
	RunService.PreRender:Connect(frameStep)
	-- F, or the d-pad's right, outside build mode: the card's Upgrade button while one is up, else into build mode with
	-- the Upgrade tool on.
	Input.onPressed("UpgradeHere", function()
		if not upgradeShown() then
			BuildMode.upgradeHere()
		end
	end)
end

return Inspect
