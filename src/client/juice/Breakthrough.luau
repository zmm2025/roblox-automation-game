--!strict
-- The moment that a layer opens: the floor rumbles, doors below the Core split, and the player rides down the shaft into
-- the new layer. The server has already opened it, so all of this is for show, and it ends with the player standing
-- there.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Cues = require("../play/Cues")
local LayerPalettes = require(ReplicatedStorage.Shared.LayerPalettes)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Pieces = require(script.Parent.Parent.factory.Pieces)
local Shake = require(script.Parent.Shake)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Breakthrough = {}

local RUMBLE_SECONDS = 1.5
local SPLIT_SECONDS = 0.9
local RIDE_SECONDS = 3
local ARRIVE_SECONDS = 1.7
local HANDOVER_SECONDS = 0.7
-- With reduced motion: how long the screen takes to fade out, and in.
local FADE_SECONDS = 0.45

local COINS = 14

-- The platform, the doors and the camera, in the plot's own space. The shaft is past z = 96.
local MIDDLE_X = WorldConfig.FLOOR_SIZE / 2
local PLATFORM_Z = 122
local PLATFORM_STUDS = 14
local DOORS_Y = -9
local DOOR_STUDS = 34
local CAMERA = Vector3.new(MIDDLE_X + 15, 15, 163)
local CAMERA_LOW = Vector3.new(MIDDLE_X - 10, 7, 152)
local RIDE_FIELD_OF_VIEW = 84
-- Where the player ends up, in cells: in front of the Core, facing in.
local LANDING = { x = 11.5, z = 20 }
-- Behind them, and looking over their head.
local BEHIND = Vector3.new(0, 7, 15)
local STANDING_STUDS = 3.2

local isPlaying = false

local function smooth(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

local function rootOf(): (BasePart?, Humanoid?)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character.PrimaryPart
	if root and humanoid and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil, nil
end

-- The set -------------------------------------------------------------------------------------------------------------

type Set = {
	folder: Folder,
	platform: { { part: BasePart, offset: CFrame } },
	doors: { BasePart },
	light: BasePart,
	glow: PointLight,
	streaks: ParticleEmitter,
	shards: ParticleEmitter,
}

local function particles(parent: Instance, color: Color3): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Parent = parent
	return emitter
end

local function buildSet(layer: number): Set
	local palette = LayerPalettes[layer]
	local glowColor, accent = Color3.fromHex(palette.glow), Color3.fromHex(palette.accent)
	local folder = Instance.new("Folder")
	folder.Name = "Breakthrough"
	local function part(size: Vector3, color: Color3, material: Enum.Material): Part
		local made = Pieces.block(size, color, material)
		made.Parent = folder
		return made
	end

	local platform: { { part: BasePart, offset: CFrame } } = {}
	local onEnd = CFrame.Angles(0, 0, math.pi / 2)
	for _, disc in
		{
			{ size = PLATFORM_STUDS, height = 1.2, y = -0.6, color = Color3.fromHex("#3a2360"), neon = false },
			{ size = PLATFORM_STUDS + 1.4, height = 0.5, y = -0.9, color = glowColor, neon = true },
			{ size = PLATFORM_STUDS * 0.55, height = 1.3, y = -0.6, color = accent, neon = true },
		}
	do
		local made = part(
			Vector3.new(disc.height, disc.size, disc.size),
			disc.color,
			if disc.neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		)
		made.Shape = Enum.PartType.Cylinder
		table.insert(platform, { part = made :: BasePart, offset = CFrame.new(0, disc.y, 0) * onEnd })
	end

	local doors: { BasePart } = {}
	for _ = 1, 2 do
		table.insert(
			doors,
			part(Vector3.new(DOOR_STUDS, 3, DOOR_STUDS * 2), Color3.fromHex("#4a2f7d"), Enum.Material.Slate)
		)
		table.insert(doors, part(Vector3.new(1.4, 3.2, DOOR_STUDS * 2), glowColor, Enum.Material.Neon))
	end

	-- What floods up when they open.
	local light = part(Vector3.new(70, 26, 26), glowColor, Enum.Material.Neon)
	light.Shape = Enum.PartType.Cylinder
	light.Transparency = 1
	local glow = Instance.new("PointLight")
	glow.Color = glowColor
	glow.Range = 60
	glow.Brightness = 0
	glow.Parent = platform[1].part

	local streaks = particles(platform[1].part, accent)
	streaks.Lifetime = NumberRange.new(0.5, 0.9)
	streaks.Rate = 160
	streaks.Speed = NumberRange.new(45, 80)
	-- The platform's cylinder is on its side, so its right is up.
	streaks.EmissionDirection = Enum.NormalId.Right
	streaks.SpreadAngle = Vector2.new(8, 8)
	streaks.Squash = NumberSequence.new(3)
	streaks.Orientation = Enum.ParticleOrientation.VelocityParallel
	streaks.Size = NumberSequence.new(0.5, 0)
	streaks.Shape = Enum.ParticleEmitterShape.Cylinder

	local shards = particles(platform[1].part, glowColor)
	shards.Lifetime = NumberRange.new(0.8, 1.6)
	shards.Speed = NumberRange.new(25, 60)
	shards.SpreadAngle = Vector2.new(180, 180)
	shards.Acceleration = Vector3.new(0, -45, 0)
	shards.RotSpeed = NumberRange.new(-300, 300)
	shards.Size = NumberSequence.new(1.8, 0)

	folder.Parent = workspace
	return {
		folder = folder,
		platform = platform,
		doors = doors,
		light = light,
		glow = glow,
		streaks = streaks,
		shards = shards,
	}
end

-- `open` is from 0 to 1.
local function placeDoors(set: Set, plot: CFrame, y: number, open: number)
	local apart = DOOR_STUDS * 1.1 * open
	for index, side in { -1, 1 } do
		local middle = MIDDLE_X + side * (DOOR_STUDS / 2 + apart)
		set.doors[index * 2 - 1].CFrame = plot * CFrame.new(middle, y, PLATFORM_Z)
		set.doors[index * 2].CFrame = plot * CFrame.new(middle - side * (DOOR_STUDS / 2 - 0.7), y, PLATFORM_Z)
	end
end

local function placePlatform(set: Set, plot: CFrame, y: number)
	local at = plot * CFrame.new(MIDDLE_X, y, PLATFORM_Z)
	for _, piece in set.platform do
		piece.part.CFrame = at * piece.offset
	end
end

-- Playing it ------------------------------------------------------------------------------------------------------------

-- Calls back each frame, with how far through it is from 0 to 1, for some seconds.
local function over(seconds: number, step: (t: number) -> ())
	local startedAt = os.clock()
	while true do
		local t = math.min((os.clock() - startedAt) / seconds, 1)
		step(t)
		if t >= 1 then
			return
		end
		RunService.PreRender:Wait()
	end
end

local function land(plotIndex: number, floor: number): CFrame
	local at = WorldConfig.cellToWorld(plotIndex, floor, LANDING.x, LANDING.z) * CFrame.new(0, STANDING_STUDS, 0)
	local root = rootOf()
	if root then
		local character = root.Parent :: Model
		root.Anchored = false
		character:PivotTo(at)
		root.AssemblyLinearVelocity = Vector3.zero
	end
	return at
end

local function celebrate(cash: number)
	Cues.play("Arrive")
	Store.toast(Text.fill(Strings.breakthrough.reward, { cash = NumberFormat.cash(cash) }), "success", "coin")
	local camera = workspace.CurrentCamera
	if camera then
		Store.throwCoins(camera.ViewportSize * Vector2.new(0.5, 0.55), COINS)
	end
end

-- Without the ride: the screen fades out on one layer and in on the next.
local function fade(plotIndex: number, layer: number, cash: number)
	Store.setCinematic({ layer = layer, stage = "rumble" })
	Cues.play("Rumble")
	task.wait(RUMBLE_SECONDS)
	Store.setCinematic({ layer = layer, stage = "ride" })
	task.wait(FADE_SECONDS)
	land(plotIndex, layer)
	task.wait(0.2)
	Store.setCinematic({ layer = layer, stage = "arrive" })
	celebrate(cash)
	task.wait(ARRIVE_SECONDS)
end

local function ride(plotIndex: number, layer: number, cash: number)
	local camera = workspace.CurrentCamera
	local root = rootOf()
	if camera == nil or root == nil then
		return
	end
	local plot = WorldConfig.plotCFrame(plotIndex)
	local floorAbove, floorBelow = -(layer - 2) * WorldConfig.FLOOR_HEIGHT, -(layer - 1) * WorldConfig.FLOOR_HEIGHT
	local set = buildSet(layer)
	local typeBefore, fieldBefore = camera.CameraType, camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable

	-- The camera goes by how far down the platform is.
	local function view(y: number, low: number): CFrame
		local from = CAMERA:Lerp(CAMERA_LOW, low) + Vector3.yAxis * y
		local to = Vector3.new(MIDDLE_X, y + 3, PLATFORM_Z - 26 * low)
		return CFrame.lookAt(plot * from, plot * to)
	end
	local function carry(y: number)
		placePlatform(set, plot, y)
		local now = rootOf()
		if now then
			now.Anchored = true
			-- Looking out at the camera.
			now.CFrame = plot
				* CFrame.new(MIDDLE_X, y + STANDING_STUDS, PLATFORM_Z)
				* CFrame.Angles(0, math.pi + 0.3, 0)
		end
	end

	local function run()
		-- The floor rumbles as the camera pulls out.
		Store.setCinematic({ layer = layer, stage = "rumble" })
		Cues.play("Rumble")
		placeDoors(set, plot, floorAbove + DOORS_Y, 0)
		placePlatform(set, plot, floorAbove - 20)
		local from = camera.CFrame
		local middle = plot * Vector3.new(MIDDLE_X, floorAbove + 4, 70)
		over(RUMBLE_SECONDS, function(t)
			Shake.setRumble(0.35 + 0.45 * t)
			local eye = from.Position:Lerp(view(floorAbove, 0).Position, smooth(t))
			camera.CFrame = from:Lerp(CFrame.lookAt(eye, middle), smooth(t * 1.6)).Rotation + eye
			set.glow.Brightness = 2 * t
		end)

		-- The doors split, and the light floods up.
		Store.setCinematic({ layer = layer, stage = "ride" })
		Cues.play("Breakthrough", nil)
		Shake.setRumble(0)
		Shake.add(1)
		set.shards:Emit(70)
		local turned = camera.CFrame
		local doorsY = floorAbove + DOORS_Y
		over(SPLIT_SECONDS, function(t)
			carry(floorAbove + 1)
			placeDoors(set, plot, doorsY, smooth(t))
			set.light.CFrame = plot * CFrame.new(MIDDLE_X, doorsY - 34, PLATFORM_Z) * CFrame.Angles(0, 0, math.pi / 2)
			set.light.Transparency = 1 - 0.45 * smooth(t)
			camera.CFrame = turned:Lerp(view(floorAbove + 1, 0), smooth(t))
		end)

		-- Down.
		Cues.play("Ride")
		set.streaks.Enabled = true
		over(RIDE_SECONDS, function(t)
			local way = smooth(t)
			local y = floorAbove + 1 + (floorBelow - floorAbove) * way
			carry(y)
			camera.CFrame = view(y, way)
			camera.FieldOfView = fieldBefore + (RIDE_FIELD_OF_VIEW - fieldBefore) * math.sin(math.pi * t)
			Shake.setRumble(0.35 * math.sin(math.pi * t))
			set.light.Transparency = 0.55 + 0.45 * way
		end)

		-- There.
		Shake.setRumble(0)
		Shake.add(0.7)
		set.streaks.Enabled = false
		set.shards:Emit(90)
		camera.FieldOfView = fieldBefore
		Store.setCinematic({ layer = layer, stage = "arrive" })
		celebrate(cash)
		over(ARRIVE_SECONDS, function(t)
			local y = floorBelow + 1
			carry(y)
			camera.CFrame = view(y, 1) * CFrame.new(0, 0, -5 * smooth(t))
		end)

		-- Over to the player, seen from behind.
		local standing = land(plotIndex, layer)
		local last = camera.CFrame
		local behind = standing * CFrame.new(BEHIND)
		local goal = CFrame.lookAt(behind.Position, standing.Position + Vector3.yAxis * 2)
		over(HANDOVER_SECONDS, function(t)
			camera.CFrame = last:Lerp(goal, smooth(t))
		end)
	end

	-- Whatever goes wrong, they get their character and their camera back.
	local ok, message: any = pcall(run :: () -> ...any)
	Shake.setRumble(0)
	local now = rootOf()
	if now and now.Anchored then
		land(plotIndex, layer)
	end
	camera.FieldOfView = fieldBefore
	camera.CameraType = if typeBefore == Enum.CameraType.Scriptable then Enum.CameraType.Custom else typeBefore
	set.folder:Destroy()
	if not ok then
		warn(message)
	end
end

-- Plays it for a layer that has just opened, with the cash it came with.
function Breakthrough.play(layer: number, cash: number)
	local plotIndex = SimClient.localPlot()
	if isPlaying or plotIndex == nil then
		return
	end
	isPlaying = true
	if GuiService.ReducedMotionEnabled then
		fade(plotIndex, layer, cash)
	else
		ride(plotIndex, layer, cash)
	end
	Store.setCinematic(nil)
	isPlaying = false
end

return Breakthrough
