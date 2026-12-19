--!strict
-- Says what something is, on one small card: whatever the player points at, taps, or has in hand.
--
--   Building: the part in hand (what it's for, where it goes, its rates and keys), or else the building picked or
--   pointed at (its name, Level and rates a minute). The card sits beside the build bar, at the screen's left edge.
--   Otherwise: a building, an item on a belt or an ore rock, pointed at with the mouse for a moment, tapped, or aimed at
--   with a gamepad for a moment. The card sits beside it, and goes when the player points away, or a few seconds after
--   a tap.
--
-- Nothing here is hover-only: a tap does what pointing does.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Aim = require(script.Parent.Aim)
local BuildMode = require(script.Parent.BuildMode)
local Content = require(ReplicatedStorage.Shared.content.Content)
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local Facts = require(script.Parent.Facts)
local InspectCard = require("../ui/hud/InspectCard")
local Items = require(script.Parent.Parent.factory.Items)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Orders = require(script.Parent.Orders)
local Quote = require(script.Parent.Quote)
local Store = require("../state/Store")
local Theme = require("../ui/Theme")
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
-- Pixels between the card and what it is about, or the build bar.
local GAP = 18
local EDGE = 8

-- What the card is about.
type Subject = {
	key: string,
	make: () -> Facts.Card?,
	-- Where it is, for a card beside it; nil for a card by the build bar.
	at: Vector3?,
}

local card = Vide.source(nil :: Facts.Card?)
local frame: Frame? = nil
local ownGui: ScreenGui? = nil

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
	return {
		key = `building {id}`,
		at = at,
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
	end
	return subject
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
	if mode == "mouse" and Aim.isOverUi(point) then
		candidate = nil
		return nil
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
		return candidate
	end
	return nil
end

-- The ScreenGui the build bar is in, and the bar, when it is on screen.
local function findBar(): (ScreenGui?, GuiObject?)
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local bar = playerGui and playerGui:FindFirstChild("BuildBar", true)
	if bar and bar:IsA("GuiObject") and bar.Visible and bar.AbsoluteSize.X > 0 then
		return bar:FindFirstAncestorOfClass("ScreenGui"), bar
	end
	return nil, nil
end

-- The size of the screen that the HUD lays itself out in: all of it, or the part a Studio capture pretends is the
-- screen.
local function hudSize(): Vector2
	return Viewport.pretend() or (ownGui :: ScreenGui).AbsoluteSize
end

local function place(subject: Subject)
	local shownFrame = frame :: Frame
	local size = shownFrame.AbsoluteSize
	local at = subject.at
	if at == nil then
		-- Beside the build bar at the screen's left edge, where the left rail was, so that it never covers the ghost it
		-- is about in the middle. Where the bar leaves no room beside it, over the bar's left end instead. In the bar's
		-- own ScreenGui, so that the two line up whatever its insets.
		local gui, bar = findBar()
		if gui and bar then
			if shownFrame.Parent ~= gui then
				shownFrame.Parent = gui
			end
			local corner = bar.AbsolutePosition - gui.AbsolutePosition
			if corner.X - EDGE * 2 >= size.X then
				shownFrame.Position = UDim2.fromOffset(EDGE, corner.Y + bar.AbsoluteSize.Y)
			else
				shownFrame.Position = UDim2.fromOffset(math.max(EDGE, corner.X), corner.Y - GAP)
			end
			return
		end
		-- No bar to go over: the bottom middle of the screen.
		if shownFrame.Parent ~= ownGui then
			shownFrame.Parent = ownGui
		end
		local screen = hudSize()
		shownFrame.Position = UDim2.fromOffset(screen.X / 2 - size.X / 2, screen.Y - GAP * 6)
		return
	end
	if shownFrame.Parent ~= ownGui then
		shownFrame.Parent = ownGui
	end
	-- Beside it: on its right if there's room, else on its left, and never off the screen.
	local viewport = workspace.CurrentCamera:WorldToViewportPoint(at)
	local point = Vector2.new(viewport.X, viewport.Y) - GuiService:GetGuiInset()
	local screen = hudSize()
	local left = point.X + GAP
	if left + size.X > screen.X - EDGE then
		left = point.X - GAP - size.X
	end
	left = math.clamp(left, EDGE, math.max(EDGE, screen.X - size.X - EDGE))
	local bottom = math.clamp(point.Y + size.Y / 2, size.Y + EDGE, screen.Y - EDGE)
	shownFrame.Position = UDim2.fromOffset(left, bottom)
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
		end
		return
	end
	if shown == nil or shown.key ~= subject.key or now - refreshedAt > REFRESH_SECONDS then
		refreshedAt = now
		card(subject.make())
	end
	shown = subject
	place(subject)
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
	local gui = Instance.new("ScreenGui")
	gui.Name = "Inspect"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = Theme.zIndex.overlay
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	ownGui = gui
	Vide.mount(function()
		frame = InspectCard(card)
		return frame
	end, gui)
	UserInputService.TouchTapInWorld:Connect(function(position, isTaken)
		onTap({ position }, isTaken)
	end)
	RunService.PreRender:Connect(frameStep)
end

return Inspect
