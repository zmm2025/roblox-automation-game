--!strict
-- The ride down to a new layer, played whole on stand-ins: what the camera sees on the way and once the player is
-- there, held against the Core's and the rocks' real shapes, and when the title and the HUD come and go.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox") :: any
local serde = require("@lune/serde")

local Floors = require("../../../src/shared/content/Floors")
local Visuals = require("../../../src/shared/content/Visuals")
local WorldConfig = require("../../../src/shared/WorldConfig")
local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local none = function() end
local HALF_VIEW = math.tan(math.rad(70) / 2)
-- A computer's screen, a phone's, and the widest window the pictures are taken in.
local SHAPES = { 16 / 9, 667 / 375, 1913 / 865 }
-- How long the ride took before the title had to leave first, and with reduced motion.
local RIDE_SECONDS, STILL_SECONDS = 8, 4.15

type Vector = { X: number, Y: number, Z: number }
-- In a floor's own space.
type Box = { x0: number, y0: number, z0: number, x1: number, y1: number, z1: number }
type Frame = { eye: Vector, look: Vector, stage: string? }

local lock = serde.decode("json", fs.readFile("assets/assets.lock.json"))

-- A model's parts, stood at a point.
local function boxes(name: string, x: number, y: number, z: number, scale: number): { Box }
	local list = {}
	for _, part in lock[name].parts do
		local halfX, halfY, halfZ = part.size[1] / 2, part.size[2] / 2, part.size[3] / 2
		table.insert(list, {
			x0 = x + (part.cframe[1] - halfX) * scale,
			y0 = y + (part.cframe[2] - halfY) * scale,
			z0 = z + (part.cframe[3] - halfZ) * scale,
			x1 = x + (part.cframe[1] + halfX) * scale,
			y1 = y + (part.cframe[2] + halfY) * scale,
			z1 = z + (part.cframe[3] + halfZ) * scale,
		})
	end
	return list
end

-- The Core on a floor: its intake, and the column that stands on it.
local cellX, cellZ = WorldConfig.rectCentre(WorldConfig.CORE)
local coreX, coreZ = (cellX + 0.5) * WorldConfig.CELL, (cellZ + 0.5) * WorldConfig.CELL
local CORE = boxes(Visuals.core, coreX, 0, coreZ, 1)
for _, box in boxes("core_column", coreX, lock[Visuals.core].parts[1].size[2], coreZ, 1) do
	table.insert(CORE, box)
end

-- Each of a layer's rocks, as big as they come and turned either way.
local function rocks(layer: number): { Box }
	local list = {}
	for _, node in Floors[layer].nodes do
		local x, z = (node.x + 1) * WorldConfig.CELL, (node.z + 1) * WorldConfig.CELL
		local reach, high = 0, 0
		for _, box in boxes(Visuals.nodes[node.item], 0, 0, 0, Visuals.nodeScale[2]) do
			reach = math.max(reach, -box.x0, box.x1, -box.z0, box.z1)
			high = math.max(high, box.y1)
		end
		table.insert(list, { x0 = x - reach, y0 = 0, z0 = z - reach, x1 = x + reach, y1 = high, z1 = z + reach })
	end
	return list
end

-- How much of the view some boxes cover, as a share.
local function share(frame: Frame, list: { Box }, shape: number): number
	local eye, look = frame.eye, frame.look
	local level = math.sqrt(look.X ^ 2 + look.Z ^ 2)
	local rightX, rightZ = -look.Z / level, look.X / level
	local upX, upY, upZ = -look.X * look.Y / level, level, -look.Z * look.Y / level
	local across, high = 96, 54
	local covered = 0
	for column = 1, across do
		local right = ((column - 0.5) / across * 2 - 1) * HALF_VIEW * shape
		for row = 1, high do
			local up = (1 - (row - 0.5) / high * 2) * HALF_VIEW
			local wayX = look.X + right * rightX + up * upX
			local wayY = look.Y + up * upY
			local wayZ = look.Z + right * rightZ + up * upZ
			for _, box in list do
				local ax, bx = (box.x0 - eye.X) / wayX, (box.x1 - eye.X) / wayX
				local ay, by = (box.y0 - eye.Y) / wayY, (box.y1 - eye.Y) / wayY
				local az, bz = (box.z0 - eye.Z) / wayZ, (box.z1 - eye.Z) / wayZ
				local enter = math.max(0, math.min(ax, bx), math.min(ay, by), math.min(az, bz))
				local leave = math.min(math.max(ax, bx), math.max(ay, by), math.max(az, bz))
				if enter < leave then
					covered += 1
					break
				end
			end
		end
	end
	return covered / (across * high)
end

-- How far a point is from the nearest of some boxes.
local function distance(point: Vector, list: { Box }): number
	local nearest = math.huge
	for _, box in list do
		local x = math.max(box.x0 - point.X, 0, point.X - box.x1)
		local y = math.max(box.y0 - point.Y, 0, point.Y - box.y1)
		local z = math.max(box.z0 - point.Z, 0, point.Z - box.z1)
		nearest = math.min(nearest, math.sqrt(x * x + y * y + z * z))
	end
	return nearest
end

type Played = {
	-- What the camera saw in each frame, in the space of the floor it was on.
	frames: { Frame },
	-- Where the player was put down.
	spot: Vector,
	seconds: number,
	-- How many frames the HUD was up with some of the title still there.
	overlapping: number,
	-- What was said while the HUD was away, and after.
	during: number,
	after: number,
}

local function play(layer: number, still: boolean): Played
	local ui: any
	ui = uikit.new({
		["src/client/state/Comfort.luau"] = {
			still = function()
				return still
			end,
			shake = function()
				return 0
			end,
			particles = function()
				return 0
			end,
		},
		["src/client/factory/Pieces.luau"] = {
			block = function()
				return ui.newInstance("Part")
			end,
		},
		["src/client/camera/Clearing.luau"] = {
			caveParts = function()
				return {}
			end,
			count = function()
				return 0
			end,
		},
		["src/client/juice/Shake.luau"] = { setRumble = none, add = none },
		["src/client/play/Cues.luau"] = { play = none },
		["src/client/sim/SimClient.luau"] = {
			localPlot = function()
				return 1
			end,
		},
	})
	local plot = roblox.CFrame.new(WorldConfig.plotToWorldXYZ(1, 0, 0, 0)) * roblox.CFrame.Angles(0, math.pi, 0)
	local camera = ui.newInstance("Camera", true)
	camera.CFrame = plot * roblox.CFrame.new(20, -(layer - 2) * WorldConfig.FLOOR_HEIGHT + 10, 60)
	camera.FieldOfView = 70
	camera.ViewportSize = roblox.Vector2.new(1920, 1080)
	ui.workspace.CurrentCamera = camera
	local spot = nil
	local root: any = { CFrame = roblox.CFrame.new(), Anchored = false }
	local character = {
		PrimaryPart = root,
		FindFirstChildOfClass = function()
			return { Health = 100 }
		end,
		PivotTo = function(_, at: any)
			root.CFrame = at
			spot = at
		end,
	}
	root.Parent = character
	ui.services.Players.LocalPlayer.Character = character

	local Store = ui.load("src/client/state/Store")
	local Vide = ui.load("Packages/Vide")
	local gui = ui.newInstance("ScreenGui", true)
	Vide.mount(function()
		return ui.load("src/client/ui/hud/BreakthroughView")()
	end, gui)
	local WorldThere = ui.load("src/shared/WorldConfig")
	WorldThere.plotCFrame = function()
		return plot
	end
	WorldThere.cellToWorld = function(_, floor: number, x: number, z: number)
		local cell = WorldConfig.CELL
		return plot * roblox.CFrame.new((x + 0.5) * cell, -(floor - 1) * WorldConfig.FLOOR_HEIGHT, (z + 0.5) * cell)
	end
	local titles = {}
	for _, one in ui.inside(gui) do
		if one.Name == "arrive" or one.Name == "rumble" then
			table.insert(titles, one)
		end
	end
	expect(#titles).toBe(2)

	-- The ride draws each frame as it comes.
	local drawing: thread? = nil
	ui.services.RunService.PreRender.Wait = function()
		drawing = coroutine.running()
		coroutine.yield()
	end

	local played: Played =
		{ frames = {}, spot = { X = 0, Y = 0, Z = 0 }, seconds = 0, overlapping = 0, during = 0, after = 0 }
	local done = false
	coroutine.wrap(function()
		ui.load("src/client/juice/Breakthrough").play(layer, 1000)
		done = true
	end)()
	local function inFloor(at: any): Vector
		local x, y, z = at.X, at.Y, at.Z
		return { X = x, Y = (y + 6) % WorldConfig.FLOOR_HEIGHT - 6, Z = z }
	end
	repeat
		local cinematic = Store.cinematic()
		local seen = plot:Inverse() * camera.CFrame
		table.insert(played.frames, {
			eye = inFloor(seen.Position),
			look = seen.LookVector,
			stage = if cinematic then cinematic.stage else nil,
		})
		if cinematic and Store.toast() ~= nil then
			played.during += 1
		end
		ui.run(1 / 60)
		played.seconds += 1 / 60
		local waiting = drawing
		if waiting then
			drawing = nil
			assert(coroutine.resume(waiting))
		end
	until done or played.seconds > 20
	expect(done).toBe(true)
	played.after = if Vide.untrack(Store.cinematic) == nil then 1 else 0
	-- The HUD is up from here.
	for _ = 1, 60 do
		for _, title in titles do
			if title.Visible then
				played.overlapping += 1
			end
		end
		ui.run(1 / 60)
	end
	played.spot = inFloor((plot:Inverse() * spot).Position)
	return played
end

describe("the ride down to a new layer", function()
	-- The first of them is never ridden to, but it is held to the same.
	local rides: { Played } = {}
	for layer = 1, WorldConfig.LAYER_COUNT do
		rides[layer] = play(layer, false)
	end

	it("is told apart from a view with the Core right in front", function()
		-- Where the camera used to be put: 15 studs behind a player in front of the Core.
		local before: Frame = {
			eye = { X = 48, Y = 10.2, Z = 97 },
			look = { X = 0, Y = -0.316, Z = -0.949 },
			stage = "arrive",
		}
		expect(share(before, CORE, SHAPES[1]) > 0.9).toBe(true)
	end)

	it("keeps the camera out of the Core and well clear of it, all the way", function()
		for _, ride in rides do
			for _, frame in ride.frames do
				if frame.stage ~= "rumble" or frame.eye.Z > WorldConfig.FLOOR_SIZE then
					expect(distance(frame.eye, CORE) > 4).toBe(true)
				end
			end
		end
	end)

	it("shows the layer and not the Core from when the player is there", function()
		for layer, ride in rides do
			local last = ride.frames[#ride.frames]
			local arrival: Frame? = nil
			for _, frame in ride.frames do
				if frame.stage == "arrive" then
					arrival = frame
					break
				end
			end
			assert(arrival, "never arrived")
			for _, shape in SHAPES do
				-- Across the shaft it stands behind the player.
				local far, near = share(arrival, CORE, shape), share(last, CORE, shape)
				if far > 0.15 or near > 0 then
					error(string.format("layer %d: %.1f%% and %.1f%% at %.2f", layer, far * 100, near * 100, shape))
				end
				-- Some of the layer's rocks, but no wall of them, each taken as the whole box round it.
				local rock = share(last, rocks(layer), shape)
				if rock < 0.03 or rock > 0.4 then
					error(string.format("layer %d: rocks over %.1f%% at %.2f", layer, rock * 100, shape))
				end
			end
		end
	end)

	it("puts the player down clear of every rock, with nothing between them and the camera", function()
		for layer, ride in rides do
			local list = rocks(layer)
			expect(distance({ X = ride.spot.X, Y = 2, Z = ride.spot.Z }, list) > 3).toBe(true)
			local eye = ride.frames[#ride.frames].eye
			for step = 0, 10 do
				local t = step / 10
				local at = {
					X = eye.X + (ride.spot.X - eye.X) * t,
					Y = eye.Y + (ride.spot.Y - eye.Y) * t,
					Z = eye.Z + (ride.spot.Z - eye.Z) * t,
				}
				expect(distance(at, list) > 2).toBe(true)
				expect(distance(at, CORE) > 4).toBe(true)
			end
		end
	end)

	it("has the title gone before the HUD is back, and takes no longer for it", function()
		for _, still in { false, true } do
			local ride = if still then play(2, true) else rides[2]
			expect(ride.overlapping).toBe(0)
			expect(ride.during).toBe(0)
			expect(ride.after).toBe(1)
			local most = if still then STILL_SECONDS else RIDE_SECONDS
			-- A wait ends on the frame after it, so each of them adds up to one.
			expect(ride.seconds < most + 0.2).toBe(true)
		end
	end)
end)
