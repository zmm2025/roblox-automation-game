--!strict
-- Build mode: turns what the player points at and presses into changes to their factory.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Actions = require("../input/Actions")
local Aim = require(script.Parent.Aim)
local BuildTip = require("../ui/hud/BuildTip")
local ChannelTags = require(script.Parent.ChannelTags)
local Cues = require("../play/Cues")
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local Ghosts = require(script.Parent.Ghosts)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Input = require("../input/Input")
local Intent = require(script.Parent.Intent)
local Joined = require(script.Parent.Joined)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Links = require(script.Parent.Links)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Orders = require(script.Parent.Orders)
local Popups = require(script.Parent.Popups)
local Prices = require(ReplicatedStorage.Shared.rules.Prices)
local Quote = require(script.Parent.Quote)
local Reasons = require(script.Parent.Reasons)
local Rebuild = require(script.Parent.Rebuild)
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local Spot = require(script.Parent.Spot)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../ui/Theme")
local UpgradeKey = require(script.Parent.UpgradeKey)
local Vide = require(ReplicatedStorage.Packages.Vide)

local BuildMode = {}

-- How long the player can be off their plot before build mode ends.
local AWAY_SECONDS = 2
-- How often the prices are worked out again, while building and otherwise.
local REFRESH_SECONDS = 0.2
-- How often the channel numbers over tubes are looked at again.
local TAGS_SECONDS = 0.25
local IDLE_REFRESH_SECONDS = 1
-- How often what is lined up is worked out again when nothing has moved, in case the factory or the cash has changed.
local RECHECK_SECONDS = 0.2
-- A press that is shorter than this, and moves less, is a tap.
local TAP_SECONDS = 0.35
local TAP_PIXELS = 14
-- How near to the ghost, in cells, a touch has to start to drag it.
local GRAB_CELLS = 1.6
local SOUTH = 2
local UP = 1
-- How many coins fly to the cash when something is sold back.
local REFUND_COINS = 5

-- The way round of what is in hand. Until the player turns it, it goes by what's around.
local rot = SOUTH
local isAuto = true
local liftConfig = 0
-- Set when a part is picked up the way round that it should stay.
local keepRot = false
-- The building that is being moved.
local carried: number? = nil

-- A drag that is under way, and the touch that's doing it.
local drag: Intent.Drag? = nil
local dragTouch: InputObject? = nil
-- A touch that is dragging the ghost itself, and where the player has put the ghost.
local moveTouch: InputObject? = nil
local pinned: { floor: number, x: number, z: number }? = nil
local touchPoint = Vector2.zero
local touches: { [InputObject]: { at: number, from: Vector2 } } = {}
local frozenCamera: Enum.CameraType? = nil

-- What clicking would do, and what that was worked out from.
local intent: Intent.Intent? = nil
local intentKey = ""
-- What has just been placed, and where. Its ghost keeps out of the way until the player points somewhere else.
local placedSpot: string? = nil
-- The cell a drag that built something ended on, and the cell pointed at last. Nothing is drawn there until the player
-- points somewhere else, so the end of a line that worked doesn't say it can't go there.
local restingAt: string? = nil
local lastCell = ""
-- The building that's pointed at.
local pointed: number? = nil
-- Upgrade is being held, and this is the last building it upgraded.
local isSweeping = false
local swept: number? = nil
-- The building whose upgrade is showing over it, with its price, and since when.
local quoted: number? = nil
local quotedAt = 0
-- A building just upgraded. Its next price stays put away until the player points at something else or asks again, so
-- that the upgrade says one thing: that it worked.
local upgradedRest: number? = nil
-- Where it stands, when, and since when the pointer has been on nothing, after an upgrade: see UpgradeKey.rest.
local upgradedSpot = ""
local upgradedAway: number? = nil
local upgradedAt = -math.huge
-- The longest that drawing it again can take.
local REDRAW_SECONDS = 3

local drawn: Intent.Intent? = nil
local tipAt = Vector3.zero
local lastPart: string? = nil
local lastParts = ""
local wasActive = false
local awayAt: number? = nil
local refreshAt = 0
-- When to look at the channel numbers again: at once after a tube is picked or set.
local tagsAt = 0

local function refuse(reason: string)
	Ghosts.shake()
	Cues.play("Refused")
	Store.toast(Reasons.text(reason), "warning", "cross")
end

local function unlocks(): Quote.Unlocks
	return { buildings = Store.unlocks(), tiers = Store.tiers(), levels = Store.upgrades() }
end

local function spendable(): number
	return Store.cash() - Orders.owed()
end

-- Lining things up ----------------------------------------------------------------------------------------------------

-- Where the player is pointing on the screen.
local function pointer(): Vector2
	if dragTouch or moveTouch then
		return touchPoint
	end
	return if Store.inputMode() == "mouse" then Aim.mouse() else Aim.centre()
end

-- Where the player is pointing on their floor, in cells.
local function aim(plotIndex: number, floor: number): (number?, number?)
	local mode = Store.inputMode()
	if pinned and mode == "touch" and not (dragTouch or moveTouch) then
		return pinned.x, pinned.z
	end
	local ray = Aim.ray(pointer())
	if drag and Store.buildPart() == "belt" then
		-- Dragged onto the Core: the line ends there, joined on.
		local coreX, coreZ = Aim.core(plotIndex, floor, ray, drag)
		if coreX and coreZ then
			return coreX, coreZ
		end
	end
	local x, z = Aim.cell(plotIndex, floor, ray)
	if x == nil or z == nil or (mode == "mouse" and drag == nil and not Aim.isInside(x, z)) then
		return nil, nil
	end
	return Aim.clamp(x, z)
end

local function isPointerOnUi(): boolean
	return Store.inputMode() == "mouse" and drag == nil and Aim.isOverUi(Aim.mouse())
end

local function handAt(plotIndex: number, floor: number, x: number, z: number): Intent.Hand
	return {
		plotIndex = plotIndex,
		floor = floor,
		x = x,
		z = z,
		rot = rot,
		auto = isAuto,
		unlocks = unlocks(),
		cash = spendable(),
		config = liftConfig,
	}
end

local function nothing()
	intent = nil
	intentKey = ""
	placedSpot = nil
	restingAt = nil
	pointed = nil
end

-- Where a building stands, as the preview has it.
local function spotOfBuilding(id: number?): string?
	local preview = Orders.preview()
	local building = if preview and id then preview:building(id) else nil
	return if building then `{building.floor} {building.x} {building.z}` else nil
end

-- Which building would be placed, and where.
local function spotOf(ready: Intent.Intent): string?
	local ghost = ready.scene.ghosts[1]
	return if ghost then `{ghost.typeId} {ghost.floor} {ghost.x} {ghost.z}` else nil
end

-- Works out what clicking would do. `now` is for even if nothing seems to have changed.
local function lineUp(now: boolean?)
	local plotIndex, floor = Aim.standing()
	if plotIndex == nil or floor == nil or isPointerOnUi() then
		nothing()
		return
	end
	if pinned and (pinned.floor ~= floor or Aim.onScreen(plotIndex, floor, pinned.x, pinned.z) == nil) then
		pinned = nil
	end
	local x, z = aim(plotIndex, floor)
	if x == nil or z == nil then
		nothing()
		return
	end
	pointed = FactoryView.buildingFromRay(plotIndex, floor, Aim.ray(pointer()))
	lastCell = `{floor} {x // 1} {z // 1}`
	local rest = upgradedRest
	if rest then
		local spot = spotOfBuilding(pointed)
		local verdict = UpgradeKey.rest({
			upgraded = rest,
			spot = upgradedSpot,
			pointed = pointed,
			pointedSpot = spot,
			redrawing = FactoryView.buildingModel(plotIndex, rest) == nil and os.clock() - upgradedAt < REDRAW_SECONDS,
			awayFor = if upgradedAway then os.clock() - upgradedAway else 0,
		})
		if verdict == "keep" then
			upgradedAway = nil
		elseif verdict == "wait" then
			upgradedAway = upgradedAway or os.clock()
		else
			upgradedRest = nil
		end
	end
	if restingAt and restingAt ~= lastCell then
		restingAt = nil
	end
	if drag then
		-- A belt sets off the way that the player did.
		local dx, dz = math.abs(x // 1 - drag.x), math.abs(z // 1 - drag.z)
		if dx == 0 or dz == 0 then
			drag.sideways = dx > 0
		end
	end

	local tool, part, target = Store.buildTool(), Store.buildPart(), Store.buildTarget()
	local spot = `{part} {tool} {carried} {floor} {x * 2 // 1} {z * 2 // 1}`
	local more = `{rot} {isAuto} {liftConfig} {pointed} {target and target.id} {drag ~= nil}`
	local key = `{spot} {more} {Orders.version} {os.clock() // RECHECK_SECONDS}`
	if key == intentKey and not now then
		return
	end
	intentKey = key

	local preview = Orders.preview()
	if preview == nil then
		nothing()
		return
	end
	local building = if carried then preview:building(carried) else nil
	if carried and building == nil then
		-- It has gone.
		carried = nil
		Store.buildCarry(nil)
	end
	local hand = handAt(plotIndex, floor, x, z)
	local ready: Intent.Intent
	if building then
		ready = Intent.move(preview, hand, building)
	elseif tool == "remove" then
		ready = Intent.remove(preview, hand, drag, pointed)
	elseif tool == "upgrade" then
		ready = Intent.upgrade(preview, hand, drag, pointed)
	elseif tool == "move" then
		ready = Intent.point(preview, hand, pointed, Ghosts.BLUE)
	elseif part == "belt" then
		ready = Intent.belts(preview, hand, drag)
	elseif part then
		ready = Intent.place(preview, hand, part)
	else
		ready = Intent.point(preview, hand, if target then target.id else pointed, Ghosts.WHITE)
	end
	intent = ready
	if placedSpot ~= spotOf(ready) then
		placedSpot = nil
	end
	if isAuto and ready.rot then
		rot = ready.rot
	end
end

-- Doing it ------------------------------------------------------------------------------------------------------------

-- The building pointed at while building, if any.
function BuildMode.pointed(): number?
	return pointed
end

-- Whether a drag is under way, such as a belt being drawn.
function BuildMode.isDragging(): boolean
	return drag ~= nil
end

-- Ends a drag.
local function letGo()
	drag = nil
	dragTouch = nil
	moveTouch = nil
	intentKey = ""
	if frozenCamera then
		workspace.CurrentCamera.CameraType = frozenCamera
		frozenCamera = nil
	end
end

-- So that dragging something across the screen doesn't turn the camera too.
local function freezeCamera()
	if frozenCamera == nil then
		frozenCamera = workspace.CurrentCamera.CameraType
		workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
	end
end

local function celebrate(done: Intent.Intent)
	local tier = 0
	for _, command in done.commands do
		if command.kind == "SetTier" then
			tier = math.max(tier, command.tier)
		end
	end
	if done.at and tier > 0 then
		local name = (Strings.tiers :: any)[tier]
		Popups.show(Text.fill(Strings.tiers.upgradeSlam, { tier = name }), done.at, Theme.colors.gold, true)
	elseif done.at and done.price < 0 then
		Popups.show(`+{NumberFormat.cash(-done.price)}`, done.at, Theme.colors.mint)
		local point, visible = workspace.CurrentCamera:WorldToScreenPoint(done.at)
		if visible then
			Store.throwCoins(Vector2.new(point.X, point.Y), REFUND_COINS)
		end
	end
end

-- Does what is lined up, and returns whether it could.
local function commit(ready: Intent.Intent?): boolean
	if ready == nil then
		return false
	elseif ready.reason ~= "Ok" then
		refuse(ready.reason)
		return false
	end
	if #ready.commands > 0 then
		local before = Orders.preview()
		Orders.send(ready.commands)
		celebrate(ready)
		intentKey = ""
		local _, floor = Aim.standing()
		if floor then
			Joined.check(before, Orders.preview(), floor)
		end
	end
	return true
end

-- Uses a tool on one building.
local function useOn(id: number, make: typeof(Intent.remove))
	local plotIndex = Aim.standing()
	local preview = Orders.preview()
	local building = preview and preview:building(id)
	if plotIndex and preview and building then
		local hand = handAt(plotIndex, building.floor, building.x + 0.5, building.z + 0.5)
		commit(make(preview, hand, nil, id))
	end
end

-- Upgrades one building, saying one thing: the "Mk 2!" that it worked, or the one reason it can't be.
local function buyUpgrade(id: number)
	local plotIndex = Aim.standing()
	local preview = Orders.preview()
	local building = preview and preview:building(id)
	if plotIndex == nil or preview == nil or building == nil then
		return
	end
	local hand = handAt(plotIndex, building.floor, building.x + 0.5, building.z + 0.5)
	local ready = Intent.upgrade(preview, hand, nil, id)
	if ready.reason ~= "Ok" and quoted == id then
		-- The reason is already over it.
		Ghosts.shake()
		Cues.play("Refused")
		return
	end
	-- Where it stands, taken before the preview draws it again.
	local spot = spotOfBuilding(id) or ""
	if commit(ready) and #ready.commands > 0 then
		upgradedRest = id
		upgradedSpot = spot
		upgradedAway = nil
		upgradedAt = os.clock()
		quoted = nil
	end
end

-- Takes up the upgrade tool, so that the building pointed at shows its price and what changes, for nothing.
local function showUpgrade()
	if Store.buildTool() ~= "upgrade" then
		Store.setBuildTool("upgrade")
	end
	upgradedRest = nil
	intentKey = ""
end

-- Picks a building, so that the toolbar is about it.
local function pick(id: number?)
	local preview = Orders.preview()
	local building = if preview and id then preview:building(id) else nil
	if preview == nil or building == nil then
		Store.buildTarget(nil)
		Links.hide()
		tagsAt = 0
		return
	end
	local linked = Links.show(preview, building)
	tagsAt = 0
	local target = {
		id = building.id,
		typeId = building.typeId,
		tier = building.tier,
		upgrade = Quote.upgrade(building),
		refund = Quote.refund(building, preview:owned()),
		config = building.config,
		floor = building.floor,
		linked = linked,
	}
	local before = Store.buildTarget()
	if
		before == nil
		or before.id ~= target.id
		or before.tier ~= target.tier
		or before.upgrade ~= target.upgrade
		or before.refund ~= target.refund
		or before.config ~= target.config
		or before.linked ~= target.linked
	then
		Store.buildTarget(table.freeze(target))
	end
end

-- Builds the floor the player stands on again from its blueprint, as far as there's cash for.
BuildMode.rebuild = Rebuild.request

-- Sets what the picked Sorter sends straight ahead, or the picked tube's colour.
function BuildMode.configure(config: number)
	local target = Store.buildTarget()
	if
		target == nil
		or target.id <= 0
		or target.config == config
		or not Settings.isConfigurable(target.typeId)
		or not Settings.isValid(target.typeId, config)
	then
		return
	end
	Cues.play("SorterClick")
	Orders.send({ { kind = "Configure", id = target.id, config = config } })
	pick(target.id)
end

local function pickUp(id: number)
	local preview = Orders.preview()
	local building = preview and preview:building(id)
	if building then
		Store.buildTarget(nil)
		Store.buildPart(nil)
		carried = id
		rot = building.rot
		isAuto = false
		Store.buildCarry(building.typeId)
	end
end

local function dropCarried()
	carried = nil
	pinned = nil
	Store.buildCarry(nil)
end

-- Gets ready to place another of a building.
local function copy(id: number)
	local preview = Orders.preview()
	local building = preview and preview:building(id)
	if building == nil then
		return
	elseif Store.unlocks()[building.typeId] ~= true then
		refuse("NotUnlocked")
		return
	end
	rot = building.rot
	liftConfig = building.config
	keepRot = true
	lastPart = nil
	Store.holdPart(building.typeId)
end

-- Turns a building that is already there.
local function turn(id: number)
	local preview = Orders.preview()
	local building = preview and preview:building(id)
	if preview == nil or building == nil or building.id < 0 then
		return
	end
	local facing = (building.rot + 1) % 4
	local typeId, floor, x, z = building.typeId, building.floor, building.x, building.z
	local ok, reason = Spot.check(preview, typeId, floor, x, z, facing, building.config, id)
	if ok then
		Orders.send({ { kind = "Move", id = id, floor = floor, x = x, z = z, rot = facing } })
	else
		refuse(reason)
	end
end

local function place()
	local ready = intent
	if ready == nil or not commit(ready) then
		return
	end
	placedSpot = spotOf(ready)
	if Store.inputMode() == "touch" and pinned then
		local after: typeof(pinned) = nil
		if Store.buildPart() == "belt" and ready.rot then
			-- On to the next cell of the line.
			local x, z = pinned.x + Grid.DX[ready.rot + 1], pinned.z + Grid.DZ[ready.rot + 1]
			if Aim.isInside(x, z) then
				after = { floor = pinned.floor, x = x, z = z }
			end
		end
		pinned = after
	end
end

local function startDrag()
	local plotIndex, floor = Aim.standing()
	if plotIndex and floor then
		local x, z = aim(plotIndex, floor)
		if x and z then
			drag = { x = x // 1, z = z // 1, sideways = false }
		end
	end
end

local function endDrag()
	lineUp(true)
	local ready = intent
	local at = pointed
	local spot = spotOfBuilding(at) or ""
	letGo()
	if commit(ready) and ready and #ready.commands > 0 then
		restingAt = lastCell
		if Store.buildTool() == "upgrade" then
			upgradedRest = at
			upgradedSpot = spot
			upgradedAway = nil
			upgradedAt = os.clock()
			quoted = nil
		end
	end
end

-- What the player does ------------------------------------------------------------------------------------------------

-- The building that a key is for: the one that's picked, or else the one that's pointed at.
local function subject(): number?
	local target = Store.buildTarget()
	return if target then target.id else pointed
end

local function enter(): boolean
	if Aim.standing() then
		Store.setBuildActive(true)
		return true
	end
	Store.toast(Strings.build.goToPlot, "warning", "hammer")
	return false
end

local function toggle()
	if Store.buildActive() then
		Store.setBuildActive(false)
	elseif Store.screen() == nil then
		enter()
	end
end

local function chooseSlot(index: number)
	local screen = Store.screen()
	if screen ~= nil and screen ~= "build" then
		return
	end
	local slot = Store.hotbar()[index]
	if slot and not slot.unlocked then
		refuse("NotUnlocked")
	elseif slot and screen == nil and Store.buildPart() == slot.buildingId then
		Store.selectSlot(nil)
	elseif Store.buildActive() or enter() then
		Store.selectSlot(index)
	end
end

-- A click, the trigger, or the button with the tick.
local function press()
	local mode, tool, part = Store.inputMode(), Store.buildTool(), Store.buildPart()
	if mode == "mouse" and Aim.isOverUi(Aim.mouse()) then
		return
	elseif
		mode == "gamepad" and UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonL2)
	then
		-- With the left trigger too, it means remove.
		return
	end
	lineUp()
	if carried then
		if commit(intent) then
			dropCarried()
		end
	elseif tool == "move" then
		if pointed then
			pickUp(pointed)
		end
	elseif part == nil and tool == "place" then
		pick(pointed)
	elseif tool ~= "place" or (part == "belt" and mode ~= "touch") then
		startDrag()
	else
		place()
	end
end

local function release()
	if drag and dragTouch == nil then
		endDrag()
	end
end

local function rotate()
	local part = Store.buildPart()
	if part or carried then
		rot = (rot + 1) % 4
		isAuto = false
		placedSpot = nil
		if part and Kinds.of[part] == "lift" and rot == 0 and Store.currentFloor() > 1 then
			-- All the way round, it goes the other way.
			liftConfig = 1 - liftConfig
		end
	else
		local id = subject()
		if id then
			turn(id)
		end
	end
end

local function cancel()
	if drag or moveTouch then
		letGo()
	elseif carried then
		dropCarried()
	else
		Store.cancelBuild()
	end
	pinned = nil
end

local function remove()
	local target = Store.buildTarget()
	local id = if target then target.id elseif Store.inputMode() == "gamepad" then pointed else nil
	if id then
		useOn(id, Intent.remove)
		Store.buildTarget(nil)
	else
		Store.toggleBuildTool("remove")
	end
end

-- F, or Y on a gamepad: see UpgradeKey.
local function upgrade()
	local target = Store.buildTarget()
	local decision, id = UpgradeKey.decide({
		tool = Store.buildTool(),
		target = if target then target.id else nil,
		pointed = pointed,
		shown = quoted,
		shownFor = os.clock() - quotedAt,
	})
	if decision == "buy" and id then
		isSweeping = target == nil
		swept = id
		buyUpgrade(id)
	elseif decision == "show" then
		showUpgrade()
	else
		Store.toggleBuildTool("upgrade")
	end
end

local function move()
	local id = subject()
	if carried then
		dropCarried()
	elseif id then
		pickUp(id)
	else
		Store.toggleBuildTool("move")
	end
end

-- F outside build mode: into it with the upgrade tool, showing the price of what's pointed at. Nothing is spent until
-- the player presses again or clicks.
local function upgradeHere()
	if Store.buildActive() or Store.screen() ~= nil then
		return
	end
	if enter() then
		showUpgrade()
	end
end

-- Touch ---------------------------------------------------------------------------------------------------------------

local function touchBegan(input: InputObject, isTaken: boolean)
	if isTaken or not Store.buildActive() or Store.screen() ~= nil then
		return
	end
	local point = Aim.touch(input)
	local plotIndex, floor = Aim.standing()
	if plotIndex == nil or floor == nil or Aim.isOverUi(point) then
		return
	end
	touches[input] = { at = os.clock(), from = point }
	if dragTouch or moveTouch or Aim.isOverStick(point) then
		return
	end
	local ray = Aim.ray(point)
	local x, z = Aim.cell(plotIndex, floor, ray)
	local ghostX, ghostZ = aim(plotIndex, floor)
	local tool, part = Store.buildTool(), Store.buildPart()
	if x == nil or z == nil then
		return
	elseif tool == "remove" or tool == "upgrade" then
		if FactoryView.buildingFromRay(plotIndex, floor, ray) then
			drag = { x = x // 1, z = z // 1, sideways = false }
			dragTouch = input
		end
	elseif (part or carried) and ghostX and ghostZ then
		if math.max(math.abs(x - ghostX), math.abs(z - ghostZ)) <= GRAB_CELLS then
			if part == "belt" then
				drag = { x = ghostX // 1, z = ghostZ // 1, sideways = false }
				dragTouch = input
			else
				moveTouch = input
			end
		end
	end
	if dragTouch or moveTouch then
		touchPoint = point
		freezeCamera()
	end
end

local function touchMoved(input: InputObject)
	if input == dragTouch or input == moveTouch then
		touchPoint = Aim.touch(input)
	end
end

local function tap(point: Vector2)
	local plotIndex, floor = Aim.standing()
	if plotIndex == nil or floor == nil then
		return
	end
	local ray = Aim.ray(point)
	local id = FactoryView.buildingFromRay(plotIndex, floor, ray)
	local tool = Store.buildTool()
	if carried or Store.buildPart() then
		local x, z = Aim.cell(plotIndex, floor, ray)
		if x and z and Aim.isInside(x, z) then
			pinned = { floor = floor, x = x, z = z }
			placedSpot = nil
		end
	elseif tool == "place" then
		pick(id)
	elseif id == nil then
		return
	elseif tool == "remove" then
		useOn(id, Intent.remove)
	elseif tool == "upgrade" then
		buyUpgrade(id)
	else
		pickUp(id)
	end
end

local function touchEnded(input: InputObject)
	local touch = touches[input]
	if touch == nil then
		return
	end
	touches[input] = nil
	local point = Aim.touch(input)
	local isTap = os.clock() - touch.at < TAP_SECONDS and (point - touch.from).Magnitude < TAP_PIXELS
	if isTap then
		if input == dragTouch or input == moveTouch then
			letGo()
		end
		if Store.buildActive() then
			tap(point)
		end
	elseif input == dragTouch then
		touchPoint = point
		endDrag()
		pinned = nil
	elseif input == moveTouch then
		touchPoint = point
		local plotIndex, floor = Aim.standing()
		if plotIndex and floor then
			local x, z = aim(plotIndex, floor)
			pinned = if x and z then { floor = floor, x = x, z = z } else nil
		end
		letGo()
	end
end

-- Tapping the right mouse button cancels; holding it turns the camera.
local rightAt, rightFrom = 0, Vector2.zero

-- A click or tap on a Sorter outside build mode starts it with the Sorter picked, so its filter can be set.
local function openSorter(point: Vector2)
	local plotIndex, floor = Aim.standing()
	if plotIndex == nil or floor == nil or Aim.isOverUi(point) then
		return
	end
	local id = FactoryView.buildingFromRay(plotIndex, floor, Aim.ray(point))
	local preview = if id then Orders.preview() else nil
	local building = if preview and id then preview:building(id) else nil
	if building and Kinds.of[building.typeId] == "sorter" and enter() then
		pick(building.id)
	end
end

local function listen()
	UserInputService.InputBegan:Connect(function(input, isTaken)
		local outside = not isTaken and not Store.buildActive() and Store.screen() == nil
		if outside and input.UserInputType == Enum.UserInputType.MouseButton1 then
			openSorter(Aim.mouse())
		elseif outside and input.UserInputType == Enum.UserInputType.Touch then
			openSorter(Aim.touch(input))
		elseif input.UserInputType == Enum.UserInputType.Touch then
			touchBegan(input, isTaken)
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			rightAt, rightFrom = os.clock(), Aim.mouse()
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			touchMoved(input)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			touchEnded(input)
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			local isTap = os.clock() - rightAt < TAP_SECONDS and (Aim.mouse() - rightFrom).Magnitude < TAP_PIXELS
			if isTap and Store.buildActive() and Store.screen() == nil then
				cancel()
			end
		end
	end)

	Input.onPressed("ToggleBuild", toggle)
	for index = 1, Actions.slotCount do
		Input.onPressed(`Slot{index}`, function()
			chooseSlot(index)
		end)
	end
	Input.onPressed("Place", press)
	Input.onReleased("Place", release)
	Input.onPressed("Rotate", rotate)
	Input.onPressed("Cancel", cancel)
	Input.onPressed("Remove", remove)
	Input.onPressed("Move", move)
	Input.onPressed("Upgrade", upgrade)
	Input.onReleased("Upgrade", function()
		isSweeping = false
	end)
	Input.onPressed("Copy", function()
		local id = subject()
		if id then
			copy(id)
		end
	end)
	Input.onPressed("Undo", Orders.undo)
	Input.onPressed("UpgradeHere", upgradeHere)

	Orders.refused:Connect(function(reason)
		-- The ghost comes back, so that there's something to shake.
		placedSpot = nil
		refuse(reason)
	end)
	Orders.nothingToUndo:Connect(function()
		Store.toast(Strings.build.nothingToUndo, "info", "undo")
	end)
end

-- Frames --------------------------------------------------------------------------------------------------------------

-- Puts what there is to build, with the prices, in the Store.
local function refreshParts()
	local preview = Orders.preview()
	local _, standing = Aim.standing()
	local floor = standing or Store.currentFloor()
	local owned: Prices.Owned = if preview then preview:owned() else {}
	local unlocked = unlocks()
	local parts: { Store.HotbarSlot } = {}
	local byId: { [string]: Store.HotbarSlot } = {}
	local known = ""
	for _, id in Quote.parts do
		local part: Store.HotbarSlot = {
			buildingId = id,
			cost = Quote.place(id, floor, owned) or 0,
			unlocked = Quote.isUnlocked(unlocked, id, 1),
		}
		table.insert(parts, part)
		byId[id] = part
		known ..= `{part.cost}{part.unlocked} `
	end
	if known ~= lastParts then
		lastParts = known
		local hotbar: { Store.HotbarSlot } = {}
		for _, id in Quote.pins(unlocked) do
			table.insert(hotbar, byId[id])
		end
		Store.setParts(parts, hotbar)
	end

	local target = Store.buildTarget()
	if target then
		pick(target.id)
	end
end

-- What to say over the ghost.
local function tipFor(ready: Intent.Intent): Store.BuildTip?
	if ready.reason ~= "Ok" then
		return { price = ready.price, text = Reasons.text(ready.reason), ok = false }
	end
	local part = Store.buildPart()
	local text: string? = ready.note
	if part and Kinds.of[part] == "lift" then
		text = if liftConfig == UP then Strings.build.liftUp else Strings.build.liftDown
	end
	local key = (Strings.build.upgradeKeys :: any)[Store.inputMode()]
	if Store.buildTool() == "upgrade" and key and drag == nil and ready.price > 0 then
		-- One press showed the price: the same again buys it.
		text = if text
			then Text.fill(Strings.build.upgradeBuyWith, { change = text, key = key })
			else Text.fill(Strings.build.upgradeBuy, { key = key })
	end
	return if ready.price ~= 0 or text then { price = ready.price, text = text, ok = true } else nil
end

local function isSameTip(a: Store.BuildTip?, b: Store.BuildTip?): boolean
	if a == nil or b == nil then
		return a == b
	end
	return a.price == b.price and a.text == b.text and a.ok == b.ok
end

-- Which building's upgrade is showing, and since when.
local function noteQuote()
	local id = if drawn and drawn.at and drag == nil and Store.buildTool() == "upgrade" then pointed else nil
	if id ~= quoted then
		quoted = id
		quotedAt = os.clock()
	end
end

local function draw()
	-- lineUp lets go of it once the pointer is on another building, or has been on nothing it knows for a while.
	local isUpgraded = upgradedRest ~= nil and Store.buildTool() == "upgrade"
	local wanted = if (placedSpot or restingAt or isUpgraded) and drag == nil then nil else intent
	if wanted == drawn then
		return
	end
	drawn = wanted
	Ghosts.show(if wanted then wanted.scene else nil)
	local tip: Store.BuildTip? = nil
	if wanted and wanted.at then
		tipAt = wanted.at
		tip = tipFor(wanted)
	end
	if not isSameTip(tip, Store.buildTip()) then
		Store.buildTip(tip)
	end
end

local function tidy()
	letGo()
	nothing()
	carried = nil
	pinned = nil
	isSweeping = false
	upgradedRest = nil
	quoted = nil
	lastPart = nil
	isAuto = true
	draw()
end

-- Gets the ghost ready for a part that the player has just taken in hand.
local function noticePart()
	local part = Store.buildPart()
	if part == lastPart then
		return
	end
	lastPart = part
	placedSpot = nil
	if keepRot then
		isAuto = false
		keepRot = false
	elseif part then
		isAuto = true
		local _, floor = Aim.standing()
		liftConfig = if floor and floor > 1 then UP else 0
	end
end

local function checkAway(now: number)
	if Aim.standing() then
		awayAt = nil
	elseif awayAt == nil then
		awayAt = now
	elseif now - awayAt > AWAY_SECONDS then
		awayAt = nil
		Store.setBuildActive(false)
		Store.toast(Strings.build.goToPlot, "info", "hammer")
	end
end

-- Numbers every tube's channel, and makes the picked tube's channel stand out.
local function showTags()
	local preview = Orders.preview()
	if preview == nil then
		ChannelTags.hide()
		return
	end
	local target = Store.buildTarget()
	local kind = target and Kinds.of[target.typeId]
	local picked = if target and (kind == "tube_in" or kind == "tube_out") then Settings.channel(target.config) else nil
	ChannelTags.show(preview, picked)
end

local function frame(dt: number)
	local now = os.clock()
	local isActive = Store.buildActive()
	if now >= refreshAt then
		refreshAt = now + (if isActive then REFRESH_SECONDS else IDLE_REFRESH_SECONDS)
		refreshParts()
	end
	if isActive ~= wasActive then
		wasActive = isActive
		refreshAt = 0
		if not isActive then
			tidy()
			Links.hide()
			ChannelTags.hide()
		end
	end
	if not isActive then
		return
	end
	if now >= tagsAt then
		tagsAt = now + TAGS_SECONDS
		showTags()
	end

	checkAway(now)
	noticePart()
	if Store.buildTarget() == nil then
		Links.hide()
	end
	if carried and Store.buildCarry() == nil then
		carried = nil
	end
	if Store.screen() ~= nil then
		letGo()
		nothing()
	else
		lineUp()
	end
	draw()
	noteQuote()
	if isSweeping and pointed and pointed ~= swept then
		local canSweep = UpgradeKey.canSweep({
			tool = Store.buildTool(),
			target = nil,
			pointed = pointed,
			shown = quoted,
			shownFor = os.clock() - quotedAt,
		})
		if canSweep then
			swept = pointed
			buyUpgrade(pointed)
		end
	end
	Ghosts.frame(now, dt)
end

function BuildMode.start()
	Ghosts.start()
	Rebuild.start()
	Vide.mount(function()
		return BuildTip(function()
			return tipAt
		end)
	end, Players.LocalPlayer:WaitForChild("PlayerGui"))
	listen()
	RunService.PreRender:Connect(frame)
end

return BuildMode
