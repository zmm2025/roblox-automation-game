--!strict
-- What the player would do if they clicked now, and how to show it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BeltPlan = require(script.Parent.BeltPlan)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Ghosts = require(script.Parent.Ghosts)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Layout = require(script.Parent.Parent.factory.Layout)
local Orders = require(script.Parent.Orders)
local Orient = require(script.Parent.Orient)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Preview = require(script.Parent.Preview)
local Quote = require(script.Parent.Quote)
local Spot = require(script.Parent.Spot)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Throughput = require(ReplicatedStorage.Shared.rules.Throughput)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

export type Intent = {
	-- What clicking does, if it does anything.
	commands: { Types.Command },
	-- "Ok", or why it can't be done.
	reason: string,
	-- What it costs. Less than 0 pays back.
	price: number,
	scene: Ghosts.Scene,
	-- Where to put the price, and which way a single building ends up facing.
	at: Vector3?,
	rot: number?,
	-- What it changes, said under the price: "30 to 60 a minute".
	note: string?,
}

-- What the player has in hand, and where they're pointing.
export type Hand = {
	plotIndex: number,
	floor: number,
	-- In cells, with fractions.
	x: number,
	z: number,
	rot: number,
	-- Whether to work out the rotation.
	auto: boolean,
	unlocks: Quote.Unlocks,
	cash: number,
	-- A lift's config.
	config: number,
}

-- A drag from a cell. `sideways` is whether it set off east or west.
export type Drag = { x: number, z: number, sideways: boolean }

local Reason = Placement.Reason
-- The same as the server's.
local CANNOT_AFFORD = "CannotAfford"
local NOT_UNLOCKED = "NotUnlocked"
local BAD_TIER = "BadTier"
-- Belts are only upgraded in the shop.
local BELT_SPEED = "BeltSpeed"

-- How far over a building its price goes.
local TIP_STUDS = 5

local Intent = {}

local function newIntent(hand: Hand): Intent
	return {
		commands = {},
		reason = Reason.Ok,
		price = 0,
		scene = { plotIndex = hand.plotIndex, ghosts = {}, plates = {}, arrows = {}, outlines = {} },
		at = nil,
		rot = nil,
	}
end

-- Works out the price, once the commands are known.
local function settle(intent: Intent, hand: Hand)
	local scratch = Orders.preview()
	if scratch then
		intent.price = Quote.run(scratch, intent.commands)
	end
	if intent.reason == Reason.Ok and intent.price > 0 and intent.price > hand.cash then
		intent.reason = CANNOT_AFFORD
	end
end

-- Over the middle of a building.
local function over(hand: Hand, typeId: string, x: number, z: number, rot: number): Vector3
	local width, depth = Kinds.size(typeId, rot)
	local at = WorldConfig.cellToWorld(hand.plotIndex, hand.floor, x + (width - 1) / 2, z + (depth - 1) / 2)
	return at.Position + Vector3.yAxis * TIP_STUDS
end

local function colorOf(intent: Intent): Color3
	return if intent.reason == Reason.Ok then Ghosts.GOOD else Ghosts.BAD
end

local function addArrow(intent: Intent, floor: number, x: number, z: number, dir: number)
	table.insert(intent.scene.arrows, {
		floor = floor,
		x = x + Grid.DX[dir + 1],
		z = z + Grid.DZ[dir + 1],
		dir = dir,
		color = colorOf(intent),
	})
end

-- One building, with its footprint and the way things come out of it.
local function drawBuilding(
	intent: Intent,
	hand: Hand,
	building: { typeId: string, tier: number, config: number?, x: number, z: number, rot: number }
)
	local typeId, x, z, rot = building.typeId, building.x, building.z, building.rot
	local floor = hand.floor
	local def = Kinds.def[typeId]
	local farFloor = if def.kind == "lift" then Placement.liftFloor(floor, building.config) else nil
	table.insert(intent.scene.ghosts, {
		key = "part",
		typeId = typeId,
		floor = floor,
		x = x,
		z = z,
		rot = rot,
		tier = building.tier,
		look = nil,
		drop = if farFloor then farFloor - floor else nil,
		ok = intent.reason == Reason.Ok,
	})
	table.insert(intent.scene.plates, Ghosts.footprint(typeId, floor, x, z, rot, colorOf(intent), 0.8))

	local outs = Placement.outputs(def :: any, x, z, rot)
	if #outs == 0 and def.kind ~= "seller" then
		addArrow(intent, farFloor or floor, x, z, rot)
	end
	for _, cell in outs do
		addArrow(intent, floor, cell.x, cell.z, rot)
	end
	intent.at = over(hand, typeId, x, z, rot)
	intent.rot = rot
end

-- Where a drill could go, other than where it is.
local function drawNodes(intent: Intent, preview: Preview.Preview, floor: number, x: number, z: number)
	for _, node in Spot.nodes(preview, floor) do
		if node.free and (node.x ~= x or node.z ~= z) then
			table.insert(intent.scene.plates, {
				floor = floor,
				x = node.x,
				z = node.z,
				width = Content.nodeSize,
				depth = Content.nodeSize,
				color = Ghosts.GOLD,
				strength = 0.5,
			})
		end
	end
end

local function takeUp(intent: Intent, buildings: { Preview.Building })
	for _, building in buildings do
		table.insert(intent.commands, { kind = "Remove", id = building.id })
	end
end

-- Placing a building.
function Intent.place(preview: Preview.Preview, hand: Hand, typeId: string): Intent
	local intent = newIntent(hand)
	local floor, rot = hand.floor, hand.rot
	local x, z = Spot.under(preview, typeId, floor, hand.x, hand.z, rot)
	if hand.auto then
		rot = Orient.best(preview, typeId, floor, x, z, rot)
		x, z = Spot.under(preview, typeId, floor, hand.x, hand.z, rot)
	end
	local tier = Quote.tierFor(hand.unlocks, typeId)
	local config = if Kinds.of[typeId] == "lift" then hand.config else nil
	local _, reason, replaced = Spot.check(preview, typeId, floor, x, z, rot, config)
	intent.reason = reason
	takeUp(intent, replaced)
	table.insert(intent.commands, {
		kind = "Place",
		typeId = typeId,
		floor = floor,
		x = x,
		z = z,
		rot = rot,
		tier = tier,
		config = config,
	})
	settle(intent, hand)
	if not Quote.isUnlocked(hand.unlocks, typeId, 1) then
		intent.reason = NOT_UNLOCKED
	end
	if Kinds.of[typeId] == "drill" then
		drawNodes(intent, preview, floor, x, z)
	end
	drawBuilding(intent, hand, { typeId = typeId, tier = tier, config = config, x = x, z = z, rot = rot })
	return intent
end

-- Putting down a building that has been picked up.
function Intent.move(preview: Preview.Preview, hand: Hand, building: Preview.Building): Intent
	local intent = newIntent(hand)
	local typeId, floor, rot = building.typeId, hand.floor, hand.rot
	local x, z = Spot.under(preview, typeId, floor, hand.x, hand.z, rot, building.id)
	local _, reason, replaced = Spot.check(preview, typeId, floor, x, z, rot, building.config, building.id)
	intent.reason = reason
	local isBack = x == building.x and z == building.z and rot == building.rot and floor == building.floor
	if not isBack then
		takeUp(intent, replaced)
		table.insert(intent.commands, { kind = "Move", id = building.id, floor = floor, x = x, z = z, rot = rot })
		settle(intent, hand)
	end
	if Kinds.of[typeId] == "drill" then
		drawNodes(intent, preview, floor, x, z)
	end
	drawBuilding(
		intent,
		hand,
		{ typeId = typeId, tier = building.tier, config = building.config, x = x, z = z, rot = rot }
	)
	if building.floor == floor then
		table.insert(intent.scene.outlines, { id = building.id, color = Ghosts.BLUE })
	end
	return intent
end

-- Laying belts. Without a drag, it's one belt.
function Intent.belts(preview: Preview.Preview, hand: Hand, drag: Drag?): Intent
	local intent = newIntent(hand)
	local floor, rot = hand.floor, hand.rot
	local to = { x = hand.x // 1, z = hand.z // 1 }
	if hand.auto and drag == nil then
		rot = Orient.best(preview, "belt", floor, to.x, to.z, rot)
	end
	local tier = Quote.tierFor(hand.unlocks, "belt")
	local plan = BeltPlan.drag(preview, {
		floor = floor,
		from = if drag then { x = drag.x, z = drag.z } else to,
		to = to,
		rot = rot,
		sideways = drag ~= nil and drag.sideways,
		bridges = Quote.isUnlocked(hand.unlocks, "bridge", 1),
		tier = tier,
	})
	-- A drag builds what it can: only a line where nothing can be built is refused.
	local built = if drag and plan.reason ~= Reason.Ok then BeltPlan.trim(plan) else plan
	if built.changes == 0 then
		built = plan
	end
	intent.commands = BeltPlan.commands(built, floor, tier)
	intent.reason = built.reason
	intent.rot = rot
	settle(intent, hand)
	if not Quote.isUnlocked(hand.unlocks, "belt", 1) then
		intent.reason = NOT_UNLOCKED
	end

	local count = #plan.steps
	local last = plan.steps[count]
	intent.at = over(hand, "belt", if last then last.x else to.x, if last then last.z else to.z, 0)
	local scratch = Orders.preview()
	if scratch == nil or last == nil then
		return intent
	end
	for _, command in intent.commands do
		scratch:run(command)
	end
	for _, step in plan.steps do
		local there = scratch:at(floor, step.x, step.z)
		if step.action == "bridge" and there then
			there.cross = step.rot
		end
	end
	local isWhole = plan.reason == Reason.Ok and intent.reason ~= Reason.Ok
	for _, step in plan.steps do
		local there = scratch:at(floor, step.x, step.z)
		local isOk = step.reason == Reason.Ok and not isWhole
		if there and step.action ~= "keep" and step.reason ~= Reason.Occupied then
			local look = Layout.look(scratch.layout, there :: any)
			table.insert(intent.scene.ghosts, {
				key = if count == 1 then "part" else `{step.x},{step.z}`,
				typeId = there.typeId,
				floor = floor,
				x = step.x,
				z = step.z,
				rot = there.rot,
				tier = there.tier,
				look = look,
				drop = nil,
				ok = isOk,
			})
		end
		if step.action ~= "keep" or not isOk then
			table.insert(intent.scene.plates, {
				floor = floor,
				x = step.x,
				z = step.z,
				width = 1,
				depth = 1,
				color = if isOk then Ghosts.GOOD else Ghosts.BAD,
				strength = if step.reason == Reason.Ok then 0.6 else 1,
			})
		end
	end
	if plan.changes > 0 then
		addArrow(intent, floor, last.x, last.z, last.rot)
	end
	return intent
end

local function isBox(hand: Hand, drag: Drag?): boolean
	return drag ~= nil and (drag.x ~= hand.x // 1 or drag.z ~= hand.z // 1)
end

-- The buildings in a drag, or else the one that's pointed at.
local function chosen(preview: Preview.Preview, hand: Hand, drag: Drag?, pointed: number?): { Preview.Building }
	if drag and isBox(hand, drag) then
		return Spot.inside(preview, hand.floor, drag.x, drag.z, hand.x // 1, hand.z // 1)
	end
	local building = if pointed then preview:building(pointed) else nil
	return if building then { building } else {}
end

local function drawChosen(intent: Intent, hand: Hand, drag: Drag?, buildings: { Preview.Building }, color: Color3)
	if drag and isBox(hand, drag) then
		local x, z = hand.x // 1, hand.z // 1
		table.insert(intent.scene.plates, {
			floor = hand.floor,
			x = math.min(drag.x, x),
			z = math.min(drag.z, z),
			width = math.abs(drag.x - x) + 1,
			depth = math.abs(drag.z - z) + 1,
			color = color,
			strength = 0.15,
		})
	end
	for _, building in buildings do
		table.insert(
			intent.scene.plates,
			Ghosts.footprint(building.typeId, building.floor, building.x, building.z, building.rot, color, 1)
		)
		table.insert(intent.scene.outlines, { id = building.id, color = color })
	end
	local first = buildings[1]
	if first then
		intent.at = over(hand, first.typeId, first.x, first.z, first.rot)
	end
end

function Intent.remove(preview: Preview.Preview, hand: Hand, drag: Drag?, pointed: number?): Intent
	local intent = newIntent(hand)
	local buildings = chosen(preview, hand, drag, pointed)
	takeUp(intent, buildings)
	settle(intent, hand)
	drawChosen(intent, hand, drag, buildings, Ghosts.BAD)
	return intent
end

-- What upgrading these buildings by a Mk changes, when they are all the same kind at the same Mk.
local function upgradeNote(buildings: { Preview.Building }): string?
	local first = buildings[1]
	if first == nil then
		return nil
	end
	for _, building in buildings do
		if building.typeId ~= first.typeId or building.tier ~= first.tier then
			return nil
		end
	end
	local kind, now = Throughput.of(first.typeId, first.tier)
	local _, after = Throughput.of(first.typeId, first.tier + 1)
	if kind == nil or after <= now then
		return nil
	end
	local template = if kind == "boost" then Strings.selection.upgradeBoost else Strings.selection.upgradeRate
	return Text.fill(template, { from = now, to = after })
end

-- Upgrades one building by a Mk, or everything in a drag that can be and that there's cash for.
function Intent.upgrade(preview: Preview.Preview, hand: Hand, drag: Drag?, pointed: number?): Intent
	local intent = newIntent(hand)
	local buildings = chosen(preview, hand, drag, pointed)
	local upgraded: { Preview.Building } = {}
	local total = 0
	for _, building in buildings do
		local cost = Quote.upgrade(building)
		if cost == nil then
			intent.reason = if Upgrades.isLane(building.typeId) then BELT_SPEED else BAD_TIER
		elseif not Quote.isUnlocked(hand.unlocks, building.typeId, building.tier + 1) then
			intent.reason = NOT_UNLOCKED
		elseif cost > 0 and total + cost > hand.cash then
			intent.reason = CANNOT_AFFORD
			intent.price = cost
		else
			total += cost
			table.insert(upgraded, building)
			table.insert(intent.commands, { kind = "SetTier", id = building.id, tier = building.tier + 1 })
		end
	end
	if #upgraded > 0 then
		intent.reason = Reason.Ok
		intent.price = total
	end
	intent.note = upgradeNote(if #upgraded > 0 then upgraded else buildings)
	drawChosen(intent, hand, drag, if #upgraded > 0 then upgraded else buildings, Ghosts.PINK)
	return intent
end

-- Just pointing at a building.
function Intent.point(preview: Preview.Preview, hand: Hand, pointed: number?, color: Color3): Intent
	local intent = newIntent(hand)
	local building = if pointed then preview:building(pointed) else nil
	if building then
		table.insert(intent.scene.outlines, { id = building.id, color = color })
	end
	return intent
end

return Intent
