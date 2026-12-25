--!strict
-- What the player would do if they clicked now, and how to show it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BeltPlan = require(script.Parent.BeltPlan)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Ghosts = require(script.Parent.Ghosts)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Layout = require(script.Parent.Parent.factory.Layout)
local Mouths = require(script.Parent.Parent.factory.Mouths)
local Openings = require(script.Parent.Parent.factory.Openings)
local Orders = require(script.Parent.Orders)
local Orient = require(script.Parent.Orient)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Ports = require(script.Parent.Ports)
local Preview = require(script.Parent.Preview)
local Quote = require(script.Parent.Quote)
local Rates = require(script.Parent.Rates)
local Spot = require(script.Parent.Spot)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local UpgradeOffer = require(script.Parent.UpgradeOffer)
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
	-- What it changes, said under the price: "Level 2: 30 → 60/min".
	note: string?,
	-- What is still locked, for "NotUnlocked".
	locked: { typeId: string, tier: number }?,
	-- Where the spot is taken, what is in it ("Drill is here"), and what to do instead ("Try an empty spot").
	blocker: string?,
	hint: string?,
	-- Whether what is in the way is one just like it, in the same spot: nothing is drawn in red then.
	isTwin: boolean?,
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
local FLOOR_FULL = "FloorFull"
local NOT_UNLOCKED = "NotUnlocked"
local BAD_TIER = "BadTier"
-- Belts are only upgraded in the shop.
local BELT_SPEED = "BeltSpeed"
-- The Clear tool only empties belts.
local NOT_A_BELT = "NotABelt"

-- How high over a bridge's cell the arrows for its two lanes float, on top of an arrow's usual height.
local BRIDGE_UPPER_LIFT = 2.6
local BRIDGE_LOWER_LIFT = -0.8
-- How far along its lane, in cells, the lower lane's arrows sit from the bridge's middle.
local BRIDGE_LOWER_OUT = 0.6

-- How far over a building its price goes.
local TIP_STUDS = 5

local Intent = {}

local function newIntent(hand: Hand): Intent
	return {
		commands = {},
		reason = Reason.Ok,
		price = 0,
		scene = {
			plotIndex = hand.plotIndex,
			ghosts = {},
			plates = {},
			slabs = {},
			arrows = {},
			tags = {},
			targets = {},
			outlines = {},
			woken = {},
		},
		at = nil,
		rot = nil,
		note = nil,
		locked = nil,
		blocker = nil,
		hint = nil,
		isTwin = nil,
	}
end

-- Works out the price, once the commands are known.
local function settle(intent: Intent, hand: Hand)
	local scratch = Orders.preview()
	local isFull = false
	if scratch then
		intent.price, isFull = Quote.run(scratch, intent.commands)
	end
	if intent.reason == Reason.Ok and isFull then
		intent.reason = FLOOR_FULL
	elseif intent.reason == Reason.Ok and intent.price > 0 and intent.price > hand.cash then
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

-- A bridge's two lanes, each as an arrow the way its items go, at its own height: the upper one over its raised deck and
-- the lower one under it, so that how the two cross can be told by looking. `cross` is the way the crossing lane goes.
local function addBridgeArrows(intent: Intent, floor: number, x: number, z: number, rot: number, cross: number)
	local upper = if cross == (rot + 3) % 4 then cross else rot
	local lower = if upper == rot then cross else rot
	local function add(dir: number, along: number, color: Color3, lift: number)
		table.insert(intent.scene.arrows, {
			floor = floor,
			x = x + Grid.DX[dir + 1] * along,
			z = z + Grid.DZ[dir + 1] * along,
			dir = dir,
			color = color,
			lift = lift,
		})
	end
	-- The upper lane's over the middle of the deck. The deck hides the middle of the lower lane, so its arrows sit
	-- where it goes in under the arch and where it comes out, and one of them shows from any side.
	add(upper, -0.15, Mouths.GIVE, BRIDGE_UPPER_LIFT)
	add(lower, -BRIDGE_LOWER_OUT, Mouths.TAKE, BRIDGE_LOWER_LIFT)
	add(lower, BRIDGE_LOWER_OUT, Mouths.TAKE, BRIDGE_LOWER_LIFT)
end

-- Which way a bridge's crossing lane will go, as the simulation decides it (see sim/Links): away from whatever feeds it
-- from one side, and else to the right of its main lane.
local function crossingAt(preview: Preview.Preview, floor: number, x: number, z: number, rot: number): number
	local right, left = (rot + 1) % 4, (rot + 3) % 4
	local fromLeft = Ports.fedFrom(preview.layout, floor, x, z, left)
	local fromRight = Ports.fedFrom(preview.layout, floor, x, z, right)
	if fromLeft ~= fromRight then
		return if fromLeft then right else left
	end
	return right
end

-- The sides of a building that take things in and send them out: a word over each side, and with `arrows`, an arrow
-- beside each cell.
local function addFlow(
	intent: Intent,
	floor: number,
	typeId: string,
	x: number,
	z: number,
	rot: number,
	arrows: boolean
)
	local sides: { [number]: { x: number, z: number, count: number, way: Openings.Way } } = {}
	for _, opening in Openings.of(typeId, rot) do
		local dir = opening.dir
		local besideX, besideZ = x + opening.x + Grid.DX[dir + 1], z + opening.z + Grid.DZ[dir + 1]
		if Grid.inBounds(besideX, besideZ) then
			if arrows then
				table.insert(intent.scene.arrows, {
					floor = floor,
					x = besideX,
					z = besideZ,
					dir = if opening.way == "out" then dir else Grid.opposite(dir),
					color = if opening.way == "out" then Mouths.GIVE else Mouths.TAKE,
				})
			end
			local side = sides[dir] or { x = 0, z = 0, count = 0, way = opening.way }
			sides[dir] = side
			side.x += besideX
			side.z += besideZ
			side.count += 1
		end
	end
	for _, side in sides do
		table.insert(intent.scene.tags, {
			floor = floor,
			x = side.x / side.count,
			z = side.z / side.count,
			text = if side.way == "out" then Strings.build.flowOut else Strings.build.flowIn,
			color = if side.way == "out" then Mouths.GIVE else Mouths.TAKE,
		})
	end
end

-- Wakes the machines and sellers next to some cells, so that their ways in show at full strength with a word over
-- each side, while something is built there. `except` is a building not to wake, such as one being moved.
local function wakeAround(
	intent: Intent,
	preview: Preview.Preview,
	floor: number,
	cells: { { x: number, z: number } },
	except: number?
)
	local seen: { [number]: boolean } = {}
	for _, cell in cells do
		for dir = 0, 3 do
			local near = preview:at(floor, cell.x + Grid.DX[dir + 1], cell.z + Grid.DZ[dir + 1])
			if near and near.id > 0 and near.id ~= except and not seen[near.id] and near.floor == floor then
				seen[near.id] = true
				local takes = Openings.has(near.typeId)
				if takes then
					table.insert(intent.scene.woken, near.id)
					addFlow(intent, floor, near.typeId, near.x, near.z, near.rot, false)
				end
			end
		end
	end
end

-- While what is in hand can't go where it is, the reason says so in the middle of it: no IN or OUT words over it to
-- cover that, and nothing next to it woken. The ghost's own ways in are drawn quiet (see Ghosts).
local function hushIfRefused(intent: Intent)
	if intent.reason ~= Reason.Ok then
		intent.scene.tags = {}
		intent.scene.woken = {}
	end
end

-- The cells of a footprint.
local function cellsOf(typeId: string, x: number, z: number, rot: number): { { x: number, z: number } }
	local width, depth = Kinds.size(typeId, rot)
	local cells = {}
	for cellZ = z, z + depth - 1 do
		for cellX = x, x + width - 1 do
			table.insert(cells, { x = cellX, z = cellZ })
		end
	end
	return cells
end

-- One building, with its footprint and the way things come out of it.
local function drawBuilding(
	intent: Intent,
	hand: Hand,
	building: {
		typeId: string,
		tier: number,
		config: number?,
		x: number,
		z: number,
		rot: number,
		cross: number?,
	}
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

	if def.kind == "bridge" then
		addBridgeArrows(intent, floor, x, z, rot, building.cross or (rot + 1) % 4)
	elseif #Openings.of(typeId, rot) == 0 then
		-- Part of a line: one arrow, the way it sends things.
		addArrow(intent, farFloor or floor, x, z, rot)
	end
	-- Every side that takes things in and every side that sends them out, before anything is paid for.
	addFlow(intent, floor, typeId, x, z, rot, true)
	intent.at = over(hand, typeId, x, z, rot)
	intent.rot = rot
end

-- Where a drill could go: a gold target round each free node, and a loud green one, with a beam of light, round the
-- node the drill has snapped onto, so that a spot that will work can't be missed.
local function drawNodes(intent: Intent, preview: Preview.Preview, floor: number, x: number, z: number)
	local size = Content.nodeSize
	for _, node in Spot.nodes(preview, floor) do
		local isHere = node.x == x and node.z == z
		if isHere and intent.reason == Reason.Ok then
			table.insert(
				intent.scene.targets,
				{ floor = floor, x = x, z = z, size = size, color = Ghosts.GOOD, loud = true }
			)
			intent.note = Strings.build.drillHere
		elseif node.free and not isHere then
			table.insert(intent.scene.plates, {
				floor = floor,
				x = node.x,
				z = node.z,
				width = size,
				depth = size,
				color = Ghosts.GOLD,
				strength = 0.5,
			})
			table.insert(
				intent.scene.targets,
				{ floor = floor, x = node.x, z = node.z, size = size, color = Ghosts.GOLD, loud = false }
			)
		end
	end
end

local function takeUp(intent: Intent, buildings: { Preview.Building })
	for _, building in buildings do
		table.insert(intent.commands, { kind = "Remove", id = building.id })
	end
end

-- What is in the way of an Item Lift on the layer it goes to, by name and layer, when nothing is where it stands. Belts
-- there would be taken up; belts on the other layer aren't.
local function blockedBeyond(
	preview: Preview.Preview,
	building: { typeId: string, x: number, z: number, config: number? },
	floor: number,
	reason: string,
	ignoreId: number?
): string?
	if Kinds.of[building.typeId] ~= "lift" or (reason ~= Reason.Occupied and reason ~= Reason.OnNode) then
		return nil
	end
	local here = preview:at(floor, building.x, building.z)
	local isTaken = here ~= nil and here.id ~= ignoreId and (here.id < 0 or Kinds.of[here.typeId] ~= "belt")
	if isTaken or preview.placement.catalog.floors[floor].nodes[Grid.cell(building.x, building.z)] then
		return nil
	end
	local beyond = Placement.liftFloor(floor, building.config)
	local there = preview:at(beyond, building.x, building.z)
	local name = if there then (Strings.buildings :: any)[there.typeId] else nil
	return Text.fill(
		Strings.build.reasons.occupiedOn,
		{ name = if name then name.name else Strings.inspect.rock, layer = beyond }
	)
end

-- Where a building can't go because something is in the spot: says what is in it and what to do instead, rings what
-- is in it in red, and leaves out the ghost of a building that would stand exactly where one like it already does (just
-- placed, say), so that a red copy doesn't sit over the real one as if it had failed.
local function explainTaken(
	intent: Intent,
	preview: Preview.Preview,
	building: { typeId: string, x: number, z: number, rot: number, config: number? },
	floor: number,
	ignoreId: number?
): boolean
	local reason = intent.reason
	local beyond = blockedBeyond(preview, building, floor, reason, ignoreId)
	if beyond then
		intent.blocker = beyond
		intent.hint = Strings.build.reasons.tryEmpty
		return false
	end
	if reason ~= Reason.Occupied and reason ~= Reason.Blocked then
		return false
	end
	local typeId = building.typeId
	intent.hint = if Kinds.of[typeId] == "drill" then Strings.build.reasons.tryNode else Strings.build.reasons.tryEmpty
	local width, depth = Kinds.size(typeId, building.rot)
	local seen: { [number]: boolean } = {}
	local isTwin = false
	for cellZ = building.z, building.z + depth - 1 do
		for cellX = building.x, building.x + width - 1 do
			local there = preview:at(floor, cellX, cellZ)
			if there and there.id ~= ignoreId and not seen[there.id] then
				seen[there.id] = true
				if intent.blocker == nil then
					local name = (Strings.buildings :: any)[there.typeId]
					intent.blocker = Text.fill(
						Strings.build.reasons.occupiedBy,
						{ name = if name then name.name else Strings.build.reasons.occupied }
					)
				end
				local same = there.typeId == typeId and there.x == building.x and there.z == building.z
				if there.id > 0 then
					table.insert(
						intent.scene.outlines,
						{ id = there.id, color = if same then Ghosts.WHITE else Ghosts.BAD }
					)
				end
				isTwin = isTwin or same
			end
		end
	end
	return isTwin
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
		intent.reason, intent.locked = NOT_UNLOCKED, { typeId = typeId, tier = 1 }
	end
	if Kinds.of[typeId] == "drill" then
		drawNodes(intent, preview, floor, x, z)
	end
	local spot = { typeId = typeId, x = x, z = z, rot = rot, config = config }
	local isTwin = explainTaken(intent, preview, spot, floor, nil)
	local cross = if Kinds.of[typeId] == "bridge" then crossingAt(preview, floor, x, z, rot) else nil
	drawBuilding(
		intent,
		hand,
		{ typeId = typeId, tier = tier, config = config, x = x, z = z, rot = rot, cross = cross }
	)
	wakeAround(intent, preview, floor, cellsOf(typeId, x, z, rot))
	if isTwin then
		intent.isTwin = true
		intent.scene.ghosts = {}
		intent.scene.arrows = {}
		intent.scene.tags = {}
		intent.scene.plates = {}
		intent.scene.targets = {}
		intent.scene.woken = {}
	end
	hushIfRefused(intent)
	return intent
end

-- Putting down a building that has been picked up. An Item Lift that goes up turns to go down on Layer 1, as a new one
-- does. A move can't turn it, so there it is taken away and placed again, which costs the same.
function Intent.move(preview: Preview.Preview, hand: Hand, building: Preview.Building): Intent
	local intent = newIntent(hand)
	local typeId, floor, rot = building.typeId, hand.floor, hand.rot
	local x, z = Spot.under(preview, typeId, floor, hand.x, hand.z, rot, building.id)
	local isTurned = Kinds.of[typeId] == "lift" and Placement.liftFloor(floor, building.config) < 1
	local config = if isTurned then 0 else building.config
	local _, reason, replaced = Spot.check(preview, typeId, floor, x, z, rot, config, building.id)
	intent.reason = reason
	local isBack = x == building.x and z == building.z and rot == building.rot and floor == building.floor
	if not isBack then
		takeUp(intent, replaced)
		if isTurned then
			takeUp(intent, { building })
			table.insert(intent.commands, {
				kind = "Place",
				typeId = typeId,
				floor = floor,
				x = x,
				z = z,
				rot = rot,
				tier = building.tier,
				config = config,
			})
			intent.note = Strings.build.liftDown
		else
			table.insert(intent.commands, { kind = "Move", id = building.id, floor = floor, x = x, z = z, rot = rot })
		end
		settle(intent, hand)
	end
	if Kinds.of[typeId] == "drill" then
		drawNodes(intent, preview, floor, x, z)
	end
	local spot = { typeId = typeId, x = x, z = z, rot = rot, config = config }
	explainTaken(intent, preview, spot, floor, building.id)
	drawBuilding(intent, hand, { typeId = typeId, tier = building.tier, config = config, x = x, z = z, rot = rot })
	if building.floor == floor then
		table.insert(intent.scene.outlines, { id = building.id, color = Ghosts.BLUE })
	end
	wakeAround(intent, preview, floor, cellsOf(typeId, x, z, rot), building.id)
	hushIfRefused(intent)
	return intent
end

-- Laying belts. Without a drag, it's one belt.
-- Lays a belt's cell into the slabs over a drag: onto the last straight run when it carries straight on from it in the
-- same colour, or else as a slab of its own.
-- `from` is the side of a corner's cell that items come in at.
local function addSlab(
	intent: Intent,
	floor: number,
	x: number,
	z: number,
	rot: number,
	corner: boolean,
	ok: boolean,
	from: number?
)
	local list = intent.scene.slabs :: { Ghosts.Slab }
	local color = if ok then Ghosts.GOOD else Ghosts.BAD
	local alongX = rot % 2 == 1
	local run = list[#list]
	if run and not corner and not run.corner and run.color == color and run.floor == floor then
		if
			alongX == run.alongX
			and alongX
			and run.depth == 1
			and z == run.z
			and (x == run.x - 1 or x == run.x + run.width)
		then
			run.x = math.min(run.x, x)
			run.width += 1
			return
		elseif
			alongX == run.alongX
			and not alongX
			and run.width == 1
			and x == run.x
			and (z == run.z - 1 or z == run.z + run.depth)
		then
			run.z = math.min(run.z, z)
			run.depth += 1
			return
		end
	end
	table.insert(list, {
		floor = floor,
		x = x,
		z = z,
		width = 1,
		depth = 1,
		color = color,
		corner = corner,
		alongX = alongX,
		rot = rot,
		from = if corner then from else nil,
	})
end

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
		intent.reason, intent.locked = NOT_UNLOCKED, { typeId = "belt", tier = 1 }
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
	local drawn: { [number]: boolean } = {}
	local strip: Ghosts.Plate? = nil
	for _, step in plan.steps do
		local there = scratch:at(floor, step.x, step.z)
		local isOk = step.reason == Reason.Ok and not isWhole
		if there and step.action ~= "keep" and step.reason ~= Reason.Occupied then
			local look = Layout.look(scratch.layout, there :: any)
			drawn[Grid.cell(step.x, step.z)] = true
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
				-- A belt that is turned, or bridged over, is drawn as it will be, in place of how it is.
				replaces = if step.existing and step.existing.id > 0 then step.existing.id else nil,
			})
			if there.typeId == "belt" then
				-- A belt that bends left is fed from its left, and one that bends right from its right.
				local from = if look.bend == "left" then (there.rot + 3) % 4 else (there.rot + 1) % 4
				addSlab(intent, floor, step.x, step.z, there.rot, look.bend ~= "straight", isOk, from)
			end
		end
		if step.action ~= "keep" or not isOk then
			-- One strip for each straight run of the same colour, so that the line reads as one piece with no joins.
			local color = if isOk then Ghosts.GOOD else Ghosts.BAD
			local strength = if step.reason == Reason.Ok then 0.6 else 1
			local run = strip
			local joins = false
			if run and run.color == color and run.strength == strength then
				local alongX = run.depth == 1
					and step.z == run.z
					and (step.x == run.x - 1 or step.x == run.x + run.width)
				local alongZ = run.width == 1
					and step.x == run.x
					and (step.z == run.z - 1 or step.z == run.z + run.depth)
				if alongX then
					run.x = math.min(run.x, step.x)
					run.width += 1
					joins = true
				elseif alongZ then
					run.z = math.min(run.z, step.z)
					run.depth += 1
					joins = true
				end
			end
			if not joins then
				local made: Ghosts.Plate = {
					floor = floor,
					x = step.x,
					z = step.z,
					width = 1,
					depth = 1,
					color = color,
					strength = strength,
					whole = true,
				}
				strip = made
				table.insert(intent.scene.plates, made)
			end
		else
			strip = nil
		end
	end
	-- A belt beside the line that will change shape once it's laid, such as one that will bend to carry on from it, or
	-- lose a rail where the line joins its side: drawn as it will be, before anything is placed.
	for _, step in plan.steps do
		for dir = 0, 3 do
			local x, z = step.x + Grid.DX[dir + 1], step.z + Grid.DZ[dir + 1]
			local after = scratch:at(floor, x, z)
			local before = preview:at(floor, x, z)
			local isBelt = after ~= nil and Kinds.of[after.typeId] == "belt"
			if
				after
				and before
				and isBelt
				and after.id > 0
				and before.id == after.id
				and not drawn[Grid.cell(x, z)]
			then
				drawn[Grid.cell(x, z)] = true
				local look = Layout.look(scratch.layout, after :: any)
				if look.key ~= Layout.look(preview.layout, before :: any).key then
					table.insert(intent.scene.ghosts, {
						key = `{x},{z}`,
						typeId = after.typeId,
						floor = floor,
						x = x,
						z = z,
						rot = after.rot,
						tier = after.tier,
						look = look,
						drop = nil,
						ok = intent.reason == Reason.Ok,
						replaces = after.id,
					})
				end
			end
		end
	end
	for _, step in plan.steps do
		local there = scratch:at(floor, step.x, step.z)
		if step.action == "bridge" and there then
			addBridgeArrows(intent, floor, step.x, step.z, there.rot, step.rot)
		end
	end
	if plan.changes > 0 then
		addArrow(intent, floor, last.x, last.z, last.rot)
	end
	wakeAround(intent, preview, floor, plan.steps :: any)
	hushIfRefused(intent)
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

-- What upgrading these buildings by a Level gives, when they are all the same kind at the same Level: the next Level
-- and the change that the Upgrade button on a building's card gives (see UpgradeOffer).
local function upgradeNote(preview: Preview.Preview, buildings: { Preview.Building }): string?
	local first = buildings[1]
	if first == nil or Upgrades.isLane(first.typeId) then
		return nil
	end
	for _, building in buildings do
		if building.typeId ~= first.typeId or building.tier ~= first.tier then
			return nil
		end
	end
	return if Quote.upgrade(first) then UpgradeOffer.gives(Rates.of(preview, first)) else nil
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
			intent.reason, intent.locked = NOT_UNLOCKED, { typeId = building.typeId, tier = building.tier + 1 }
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
	intent.note = upgradeNote(preview, if #upgraded > 0 then upgraded else buildings)
	drawChosen(intent, hand, drag, if #upgraded > 0 then upgraded else buildings, Ghosts.PINK)
	return intent
end

-- Throws away the items on the run of belts pointed at, or with `whole` false on just that belt. Draws every cell that
-- it empties. Machines and what is in them are left alone.
function Intent.clear(preview: Preview.Preview, hand: Hand, pointed: number?, whole: boolean): Intent
	local intent = newIntent(hand)
	local building = if pointed and pointed > 0 then preview:building(pointed) else nil
	local kind = building and Kinds.of[building.typeId]
	if building == nil or kind == nil or Ports.solid[kind] or kind == "drill" then
		if building then
			table.insert(intent.scene.outlines, { id = building.id, color = Ghosts.BAD })
		end
		intent.reason = NOT_A_BELT
		return intent
	end
	local lanes: { Types.LaneRef } = if whole then preview.world:run(preview.plotIndex, building.id) else {}
	local seen: { [string]: boolean } = {}
	-- A blue sheet over the deck of each cell, so the run shows over its belts and items.
	local slabs = intent.scene.slabs :: { Ghosts.Slab }
	local function mark(floor: number, x: number, z: number)
		local key = `{floor},{x},{z}`
		if floor == hand.floor and not seen[key] then
			seen[key] = true
			table.insert(slabs, {
				floor = floor,
				x = x,
				z = z,
				width = 1,
				depth = 1,
				color = Ghosts.BLUE,
				corner = true,
				alongX = false,
				glow = true,
			})
		end
	end
	mark(building.floor, building.x, building.z)
	for _, lane in lanes do
		mark(lane.floor, lane.x, lane.z)
	end
	intent.commands = { { kind = "ClearBelt", id = building.id, whole = whole } }
	intent.at = over(hand, building.typeId, building.x, building.z, building.rot)
	return intent
end

-- Just pointing at a building: tinted in a tool's colour, or with none, left to the gold square and glow every pointed-at
-- building gets (HoverMark).
function Intent.point(preview: Preview.Preview, hand: Hand, pointed: number?, color: Color3?): Intent
	local intent = newIntent(hand)
	local building = if pointed then preview:building(pointed) else nil
	if building then
		if color then
			table.insert(intent.scene.outlines, { id = building.id, color = color })
		end
		if Kinds.of[building.typeId] == "bridge" then
			local cross = Layout.crossing(preview.layout, building :: any)
			addBridgeArrows(intent, building.floor, building.x, building.z, building.rot, cross)
		end
	end
	return intent
end

return Intent
