--!strict
-- The camera on a rare find that rides its belt into something, frame by frame. The simulation moves the find, the real
-- reveal and camera follow it, and what the camera sees is held against the buildings' and the Core's real shapes.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox") :: any
local serde = require("@lune/serde")

local Content = require("../../../src/shared/content/Content")
local Visuals = require("../../../src/shared/content/Visuals")
local WorldConfig = require("../../../src/shared/WorldConfig")
local harness = require("../../harness")
local simkit = require("../../simkit")
local uikit = require("../../uikit")

local describe, it = harness.describe, harness.it

local none = function() end
local function quiet(own: { [string]: any }?): any
	return setmetatable(own or {}, {
		__index = function()
			return none
		end,
	})
end

local FRAME = 1 / 60
local CELL = WorldConfig.CELL
-- A computer's screen, a phone's, and the widest window the pictures are taken in.
local SHAPES = { { 1920, 1080 }, { 667, 375 }, { 1913, 865 } }
-- The push in, and how long after its start the way back begins.
local IN_SECONDS, BACK_SECONDS = 0.5, 2.75
-- How often the view is measured, which is most of the work here. The find's place and the camera's are in every frame.
local LOOK_FRAMES = 9

-- In a floor's own space.
type Box = { x0: number, y0: number, z0: number, x1: number, y1: number, z1: number }
type Solid = { name: string, boxes: { Box } }
type Vector = { X: number, Y: number, Z: number }

local lock = serde.decode("json", fs.readFile("assets/assets.lock.json"))

-- A model's parts, stood at a point and turned by quarters.
local function boxes(name: string, x: number, y: number, z: number, rot: number): { Box }
	local list = {}
	for _, part in lock[name].parts do
		local halfX, halfY, halfZ = part.size[1] / 2, part.size[2] / 2, part.size[3] / 2
		local atX, atY, atZ = part.cframe[1], part.cframe[2], part.cframe[3]
		for _ = 1, rot do
			atX, atZ = -atZ, atX
			halfX, halfZ = halfZ, halfX
		end
		table.insert(list, {
			x0 = x + atX - halfX,
			y0 = y + atY - halfY,
			z0 = z + atZ - halfZ,
			x1 = x + atX + halfX,
			y1 = y + atY + halfY,
			z1 = z + atZ + halfZ,
		})
	end
	return list
end

local cellX, cellZ = WorldConfig.rectCentre(WorldConfig.CORE)
local coreX, coreZ = (cellX + 0.5) * CELL, (cellZ + 0.5) * CELL
local CORE: Solid = { name = "the Core", boxes = boxes(Visuals.core, coreX, 0, coreZ, 0) }
for _, box in boxes("core_column", coreX, lock[Visuals.core].parts[1].size[2], coreZ, 0) do
	table.insert(CORE.boxes, box)
end

-- How much of a view a solid covers, as a share.
local function share(eye: Vector, look: Vector, solid: Solid, view: number, shape: number): number
	local level = math.sqrt(look.X ^ 2 + look.Z ^ 2)
	local rightX, rightZ = -look.Z / level, look.X / level
	local upX, upY, upZ = -look.X * look.Y / level, level, -look.Z * look.Y / level
	local across, high = 48, 27
	local covered = 0
	for column = 1, across do
		local right = ((column - 0.5) / across * 2 - 1) * view * shape
		for row = 1, high do
			local up = (1 - (row - 0.5) / high * 2) * view
			local wayX = look.X + right * rightX + up * upX
			local wayY = look.Y + up * upY
			local wayZ = look.Z + right * rightZ + up * upZ
			for _, box in solid.boxes do
				local ax, bx = (box.x0 - eye.X) / wayX, (box.x1 - eye.X) / wayX
				local ay, by = (box.y0 - eye.Y) / wayY, (box.y1 - eye.Y) / wayY
				local az, bz = (box.z0 - eye.Z) / wayZ, (box.z1 - eye.Z) / wayZ
				local enter = math.max(0, math.min(ax, bx), math.min(ay, by), math.min(az, bz))
				if enter < math.min(math.max(ax, bx), math.max(ay, by), math.max(az, bz)) then
					covered += 1
					break
				end
			end
		end
	end
	return covered / (across * high)
end

-- Whether a solid is on the line from the camera to the find, but for the last bit, where its belt is.
local function between(eye: Vector, at: Vector, solid: Solid): boolean
	for step = 0, 40 do
		local t = step / 40 * 0.9
		local x, y, z = eye.X + (at.X - eye.X) * t, eye.Y + (at.Y - eye.Y) * t, eye.Z + (at.Z - eye.Z) * t
		for _, box in solid.boxes do
			if x > box.x0 and x < box.x1 and y > box.y0 and y < box.y1 and z > box.z0 and z < box.z1 then
				return true
			end
		end
	end
	return false
end

type Case = {
	name: string,
	layout: { any },
	floor: number?,
	-- Where the find goes in, and how far from there it is when it is first seen, along the belts.
	stop: { number },
	from: number,
	-- Where the camera is before, from the floor's corner.
	camera: { number },
	variant: string,
	size: { number },
	item: string?,
	tier: number?,
}

type Played = {
	-- The most that any one solid filled of the view, and which.
	most: number,
	what: string,
	-- How many frames something was between the camera and the find, or the find was out of the middle third.
	hidden: number,
	aside: number,
	-- How far the find got from the middle, out of 1 at the edge of the screen.
	furthest: number,
	-- The most that the camera moved and turned from one frame to the next while it was on the find, in studs and
	-- degrees, and the most that either changed by from one frame to the next, all the way there and back.
	step: number,
	turn: number,
	jolt: number,
	twist: number,
	-- How far round it went while it was in, in degrees.
	round: number,
	-- How far the find got from the nearest point of the way that was seen ahead of it, in studs.
	strayed: number,
	frames: number,
}

local function part(origin: any, box: Box): any
	local size = roblox.Vector3.new(box.x1 - box.x0, box.y1 - box.y0, box.z1 - box.z0)
	local at = origin * roblox.CFrame.new((box.x0 + box.x1) / 2, (box.y0 + box.y1) / 2, (box.z0 + box.z1) / 2)
	return {
		CFrame = at,
		Position = at.Position,
		Size = size,
		Transparency = 0,
		IsA = function(_, class: string)
			return class == "BasePart"
		end,
	}
end

local function play(case: Case): Played
	local floor = case.floor or 1
	local world = simkit.world(Content, case.layout)
	local origin = roblox.CFrame.new(WorldConfig.plotToWorldXYZ(1, 0, -(floor - 1) * WorldConfig.FLOOR_HEIGHT, 0))
		* roblox.CFrame.Angles(0, WorldConfig.plotYaw(1), 0)

	local solids: { Solid } = { CORE }
	local coreParts = {}
	for _, box in CORE.boxes do
		table.insert(coreParts, part(origin, box))
	end
	world:forEachBuilding(1, function(building: any)
		if building.floor ~= floor or building.id <= 0 then
			return
		end
		local art = (Visuals.buildings :: any)[building.typeId]
		local def: any = nil
		for _, one in Content.buildings do
			if one.id == building.typeId then
				def = one
			end
		end
		local width, depth = def.width, def.depth
		if building.rot % 2 == 1 then
			width, depth = depth, width
		end
		local x, z = (building.x + width / 2) * CELL, (building.z + depth / 2) * CELL
		local solid: Solid = { name = building.typeId, boxes = boxes(art.model, x, 0, z, building.rot) }
		if building.typeId == "lift" then
			for y = 4, 40, 4 do
				table.move(boxes("lift_segment", x, y, z, 0), 1, 2, #solid.boxes + 1, solid.boxes)
			end
		end
		table.insert(solids, solid)
	end)

	local ui: any
	-- The last part made for an item, which is the copy's once the find has gone in.
	local made: any = nil
	local ghost: any = nil
	local stubs: { [string]: any } = {
		["src/client/factory/Pieces.luau"] = {
			of = function()
				local block = {
					Color = roblox.Color3.new(1, 1, 1),
					Clone = function()
						made = ui.newInstance("Part")
						return made
					end,
				}
				return { { part = block, offset = roblox.CFrame.new(), size = roblox.Vector3.one, role = "Body" } }
			end,
		},
		["src/client/factory/Variants.luau"] = quiet(),
		["src/client/factory/ItemMover.luau"] = {
			bulk = function()
				return { move = none }
			end,
		},
		["src/client/factory/Eye.luau"] = {
			position = origin.Position,
			floor = floor,
			epoch = 1,
			framesBetween = function()
				return 1
			end,
		},
		["src/client/factory/Budget.luau"] = {
			BANDS = 1,
			band = function()
				return 1
			end,
			furthest = function()
				return 1
			end,
		},
		["src/client/state/Comfort.luau"] = quiet(),
		["src/client/camera/Clearing.luau"] = {
			nearParts = function()
				return coreParts
			end,
		},
		["src/client/sim/SimClient.luau"] = quiet({
			localPlot = function()
				return 1
			end,
		}),
	}
	for _, name in { "camera/SeeThrough", "factory/Effects", "juice/Shake", "juice/SlowMo", "play/Cues" } do
		stubs[`src/client/{name}.luau`] = quiet()
	end
	ui = uikit.new(stubs)
	ui.services.Players.LocalPlayer.Character = nil
	local handler: ((number) -> ())? = nil
	ui.services.RunService.BindToRenderStep = function(_, _, _, step)
		handler = step
	end
	ui.services.RunService.UnbindFromRenderStep = function()
		handler = nil
	end
	-- The stand-in for the floor's folder has the buildings in it.
	local within = ui.workspace
	for _, name in { "Factories", "Plot1", `Floor{floor}` } do
		local folder = ui.newInstance("Folder")
		folder.Name = name
		folder.Parent = within
		within = folder
	end
	for _, solid in solids do
		if solid ~= CORE then
			local model = ui.newInstance("Model")
			model.Name = solid.name
			model.Parent = within
			for _, box in solid.boxes do
				local piece = ui.newInstance("Part")
				for key, value in part(origin, box) do
					piece[key] = value
				end
				piece.Parent = model
			end
		end
	end
	local camera = ui.newInstance("Camera", true)
	local stood = origin * roblox.CFrame.new(case.camera[1], case.camera[2], case.camera[3])
	local there = origin * roblox.CFrame.new(case.camera[4], 3, case.camera[5])
	camera.CFrame = roblox.CFrame.lookAt(stood.Position, there.Position)
	camera.FieldOfView = 70
	camera.ViewportSize = roblox.Vector2.new(case.size[1], case.size[2])
	ui.workspace.CurrentCamera = camera

	local Items = ui.load("src/client/factory/Items")
	local Reveals = ui.load("src/client/play/Reveals")
	ui.load("src/client/state/Store").setLoaded()
	Items.start(ui.newInstance("Folder"))
	Items.add(1, {
		at = function(level: number, x: number, z: number)
			return world:buildingAt(1, level, x, z)
		end,
		kinds = ui.load("src/client/factory/Kinds").of,
		openings = ui.load("src/client/factory/Openings").of,
		crossing = function(bridge: any)
			return world:crossing(1, bridge.id)
		end,
	})
	local makeGhost = Items.ghost
	Items.ghost = function(...)
		makeGhost(...)
		ghost = made
	end

	-- How far the belts go in a second.
	local speed = 4 * 2 ^ ((case.tier or 1) - 1)
	-- Runs the factory until its first item is where the find is to be seen.
	local uid: number? = nil
	local function left(at: any): number
		local near = origin:Inverse() * at
		return math.abs(near.X - case.stop[1]) + math.abs(near.Z - case.stop[2]) + math.abs(near.Y - case.stop[3])
	end
	for _ = 1, 3000 do
		world:step()
		Items.tick(1, world)
		world:forEachItem(1, floor, function(_, _, _, _, id: number)
			uid = uid or id
		end)
		local at = uid and Items.where(1, uid)
		if at and left(at) <= case.from + speed * 0.1 then
			break
		end
	end
	local first = Items.where(1, uid)
	if first == nil or left(first) > case.from + speed * 0.1 then
		error(`{case.name}: the find never got there`)
	end

	local item = case.item or "sunstone_ore"
	local ride = Items.ahead(1, uid, 4)
	Reveals.start()
	Reveals.announce(case.variant, false, item)
	Items.rare(1, uid, item, case.variant, roblox.CFrame.new(first))

	local played: Played = {
		most = 0,
		what = "",
		hidden = 0,
		aside = 0,
		furthest = 0,
		step = 0,
		turn = 0,
		jolt = 0,
		twist = 0,
		round = 0,
		strayed = 0,
		frames = 0,
	}
	local shape = case.size[1] / case.size[2]
	local before: any = nil
	local movedBefore, turnedBefore = 0, 0
	local yaw: number? = nil
	local since, clock, count = 0, 0, 0
	local last = first
	repeat
		clock += FRAME
		if clock >= 0.1 then
			clock -= 0.1
			world:step()
			Items.tick(1, world)
		end
		Items.frame(0, function()
			return clock / 0.1
		end)
		ui.run(FRAME)
		local step = handler
		if step then
			step(FRAME)
			since += FRAME
		end
		count += 1
		assert(count < 600, "the camera never came back")
		if step == nil then
			continue
		end
		local seen = camera.CFrame
		local moved, turned = 0, 0
		if before then
			moved = (seen.Position - before.Position).Magnitude
			turned = math.deg(math.acos(math.clamp(seen.LookVector:Dot(before.LookVector), -1, 1)))
			played.jolt = math.max(played.jolt, math.abs(moved - movedBefore))
			played.twist = math.max(played.twist, math.abs(turned - turnedBefore))
		end
		movedBefore, turnedBefore = moved, turned
		before = seen
		if since <= IN_SECONDS + FRAME or since >= BACK_SECONDS then
			continue
		end
		played.step = math.max(played.step, moved)
		played.turn = math.max(played.turn, turned)
		-- The find, or its copy once it has gone in.
		local at = if ghost and ghost.CFrame then ghost.CFrame.Position else Items.where(1, uid) or last
		last = at
		played.frames += 1
		if ghost == nil then
			local on, nearest = origin:Inverse() * at, math.huge
			for _, point in ride.points do
				nearest =
					math.min(nearest, math.sqrt((point.x - on.X) ^ 2 + (point.y - on.Y) ^ 2 + (point.z - on.Z) ^ 2))
			end
			played.strayed = math.max(played.strayed, nearest)
		end
		local view = math.tan(math.rad(camera.FieldOfView) / 2)
		local on = seen:Inverse() * at
		local far = math.max(math.abs(on.X / on.Z) / (view * shape), math.abs(on.Y / on.Z) / view)
		played.furthest = math.max(played.furthest, far)
		if on.Z > 0 or far > 1 / 3 then
			played.aside += 1
		end
		local flat = origin:Inverse() * seen
		local facing = math.deg(math.atan2(flat.LookVector.X, flat.LookVector.Z))
		if yaw then
			played.round += math.abs((facing - yaw + 180) % 360 - 180)
		end
		yaw = facing
		if count % LOOK_FRAMES ~= 0 then
			continue
		end
		local eye, find = flat.Position, origin:Inverse() * at
		for _, solid in solids do
			if solid.name ~= "belt" then
				local isIn = solid.name == "lift" or solid.name == "splitter" or solid.name == "tube_in"
				if not isIn and between(eye, find, solid) then
					played.hidden += 1
					played.what = solid.name
				end
				local fills = share(eye, flat.LookVector, solid, view, shape)
				if fills > played.most then
					played.most = fills
				end
			end
		end
	until since > 0 and handler == nil
	return played
end

-- The ways that lines come into the Core, each from a Drill on one of layer 1's rocks.
local function lines(tier: number): { [string]: { layout: { any }, stop: { number } } }
	local function belts(x: number, z: number, rot: number, length: number): { any }
		return simkit.run(x, z, rot, length, 1, tier)
	end
	local put = simkit.put
	return {
		["straight from the north"] = {
			layout = simkit.join({ put("drill", 11, 17, 2) }, belts(12, 19, 2, 3)),
			stop = { 50, 88, 0.74 },
		},
		["round a corner from the west"] = {
			layout = simkit.join({ put("drill", 6, 16, 1) }, belts(8, 16, 2, 6), belts(8, 22, 1, 2)),
			stop = { 40, 90, 0.74 },
		},
		["round a corner from the east"] = {
			layout = simkit.join({ put("drill", 16, 16, 3) }, belts(15, 16, 2, 7), belts(15, 23, 3, 2)),
			stop = { 56, 94, 0.74 },
		},
		["from the west, between two rows of Forges"] = {
			layout = simkit.join({ put("drill", 6, 16, 1) }, belts(8, 16, 2, 6), belts(8, 22, 1, 2), {
				put("forge", 6, 18, 1),
				put("forge", 6, 20, 1),
				put("forge", 9, 17, 1),
				put("forge", 9, 19, 1),
			}),
			stop = { 40, 90, 0.74 },
		},
	}
end

-- Where the player's camera may be, and what it looks at.
local CAMERAS = {
	{ 48, 12, 58, 48, 74 },
	{ 24, 14, 78, 36, 78 },
	{ 76, 16, 90, 60, 80 },
}

local function describePlayed(case: Case, played: Played): string
	return string.format(
		"%s, %g studs off, %s, %dx%d, camera at %d %d: %s fills %.0f%%, hidden %d, aside %d of %d (%.2f), "
			.. "moves %.2f, turns %.1f, jolts %.2f and %.1f, round %.0f, strayed %.1f",
		case.name,
		case.from,
		case.variant,
		case.size[1],
		case.size[2],
		case.camera[1],
		case.camera[3],
		played.what,
		played.most * 100,
		played.hidden,
		played.aside,
		played.frames,
		played.furthest,
		played.step,
		played.turn,
		played.jolt,
		played.twist,
		played.round,
		played.strayed
	)
end

local function isGood(played: Played): boolean
	return played.most <= 1 / 3
		and played.hidden == 0
		and played.aside == 0
		and played.frames > 120
		and played.step < 0.6
		and played.turn < 2
		and played.jolt < 0.7
		and played.twist < 2
		and played.round < 45
		-- The points are no more than 6 studs apart, up a Lift.
		and played.strayed < 3.1
end

describe("the camera on a rare find", function()
	-- From each place the camera may be, a Golden and a Cosmic by turns.
	local function check(name: string, layout: { any }, stop: { number }, from: number, more: { [string]: any }?)
		local wrong = {}
		for index, at in CAMERAS do
			local case: Case = {
				name = name,
				layout = layout,
				stop = stop,
				from = from,
				camera = at,
				variant = if (index + from) % 2 == 0 then "golden" else "voidheart",
				size = SHAPES[(index + from // 3) % 3 + 1],
			}
			for key, value in more or ({} :: { [string]: any }) do
				(case :: any)[key] = value
			end
			local played = play(case)
			if not isGood(played) then
				table.insert(wrong, describePlayed(case, played))
			end
		end
		if #wrong > 0 then
			error(table.concat(wrong, "\n"))
		end
	end

	-- From where it is first seen, which is at its Drill's mouth.
	for name, line in lines(3) do
		it(`does so from the Drill on: {name}`, function()
			check(name, line.layout, line.stop, 200, { tier = 3 })
		end)
	end

	for tier, distances in { { 1, 4, 10 }, {}, { 10 } } do
		for name, line in lines(tier) do
			for _, from in distances do
				it(`keeps it in the middle of a clear view: {name}, {from} studs off, belts at {tier}`, function()
					check(name, line.layout, line.stop, from, { tier = tier })
				end)
			end
		end
	end

	-- What it goes into may hide it as it does, and that isn't counted.
	local function other(name: string, layout: { any }, stop: { number }, from: number, more: { [string]: any }?)
		it(`does the same where it goes {name}`, function()
			check(name, layout, stop, from, more)
		end)
	end
	local put, run, join = simkit.put, simkit.run, simkit.join
	local row = {}
	for z = 5, 17, 2 do
		table.insert(row, put("forge", 9, z, 1))
	end
	local toRow = join({ put("drill", 3, 10, 1) }, run(5, 10, 2, 3), run(5, 13, 1, 4), row)
	for _, from in { 1, 4, 10 } do
		other(`into a row of Forges, from {from} studs off`, toRow, { 36, 54, 0.74 }, from)
	end
	local toWest = join({ put("drill", 6, 16, 1) }, run(8, 16, 2, 3))
	other(
		"through a Splitter, to the Core or to either of two Forges",
		join(toWest, {
			put("splitter", 8, 19, 2),
			put("belt", 7, 19, 3),
			put("forge", 5, 18, 3),
			put("belt", 9, 19, 1),
			put("forge", 10, 19, 1),
		}, run(8, 20, 2, 2), run(8, 22, 1, 2)),
		{ 34, 76, 0.74 },
		4
	)
	other("down a Lift", join(toWest, { put("lift", 8, 19, 2, { config = 0 }) }), { 34, 76, 0.74 }, 4)
	other("into a Tube Launcher", join(toWest, { put("tube_in", 8, 19, 2) }), { 34, 76, 0.74 }, 4)
	local lower: { any } = { put("drill", 8, 12, 1, { floor = 2 }), put("lift", 10, 15, 2, { floor = 2, config = 1 }) }
	other("up a Lift", join(lower, run(10, 12, 2, 3, 2)), { 42, 60, 0.74 }, 4, { floor = 2, item = "sporeglass_ore" })
end)
