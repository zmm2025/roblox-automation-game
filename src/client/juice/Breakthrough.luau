--!strict
-- The moment that a layer opens: the floor rumbles, doors below the Core split, and the player rides down the shaft into
-- the new layer. The server has already opened it, so all of this is for show, and it ends with the player standing
-- there.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Comfort = require("../state/Comfort")
local Cues = require("../play/Cues")
local LayerPalettes = require(ReplicatedStorage.Shared.LayerPalettes)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Pieces = require(script.Parent.Parent.factory.Pieces)
local Shake = require(script.Parent.Shake)
local ShotChoice = require(script.Parent.Parent.camera.ShotChoice)
local Sight = require(script.Parent.Parent.camera.Sight)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Breakthrough = {}

-- The first of the rumble is where the player already is.
local SHUDDER_SECONDS = 0.6
local RUMBLE_SECONDS = 1.2
local SPLIT_SECONDS = 0.8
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
local DOORS_Y = -5
-- How wide each door is, and how long.
local DOOR_STUDS = 30
local DOOR_LENGTH = 44
-- Where the camera is and what it looks at, from the middle of the platform: before the ride, on the way down, and at
-- the end of it.
type Shot = { eye: Vector3, at: Vector3 }
local HIGH: Shot = { eye = Vector3.new(9, 17, 21), at = Vector3.new(0, -3, 0) }
local CLOSE: Shot = { eye = Vector3.new(7, 9, 15), at = Vector3.new(0, 1, 0) }
local LOW: Shot = { eye = Vector3.new(-6, 4.5, 14), at = Vector3.new(1, 6, -8) }
-- Other ways to frame the end of the ride, for when the cave has something in the way of the first: from the other
-- side, from higher, and closer in.
local LOW_INSTEAD: { Shot } = {
	{ eye = Vector3.new(6, 4.5, 14), at = Vector3.new(-1, 6, -8) },
	{ eye = Vector3.new(-5, 9, 12), at = Vector3.new(1, 5, -8) },
	{ eye = Vector3.new(5, 9, 12), at = Vector3.new(-1, 5, -8) },
	{ eye = Vector3.new(-3, 5, 9), at = Vector3.new(1, 6, -8) },
}
-- How far the camera eases back over the end of the ride.
local ARRIVE_BACK_STUDS = 3
-- How near a line passing a cave decoration counts as going through it, and how far around the shot they are looked at.
local CLEAR_MARGIN = 1
local CLEAR_REACH = 40
local RIDE_FIELD_OF_VIEW = 92
-- The streaks of light that they fall past.
local STREAKS = 26
local STREAK_STUDS = 9
local STREAK_SPEED = 85
-- How far above and below the platform they go.
local STREAK_REACH = 34
-- Where the player ends up, in cells: in front of the Core, facing in.
local LANDING = { x = 11.5, z = 20 }
-- Behind them, and looking over their head.
local BEHIND = Vector3.new(0, 7, 15)
local STANDING_STUDS = 3.2

local isPlaying = false
-- A deeper layer that opened while one was playing.
local deepestWaiting: number? = nil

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
	-- The light of the layer below.
	pool: BasePart,
	glow: PointLight,
	streaks: { { part: BasePart, x: number, z: number, start: number } },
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
			part(Vector3.new(DOOR_STUDS, 3, DOOR_LENGTH), Color3.fromHex("#4a2f7d"), Enum.Material.Slate)
		)
		table.insert(doors, part(Vector3.new(1, 3.2, DOOR_LENGTH), glowColor, Enum.Material.Neon))
	end

	-- What floods up when they open.
	local pool = part(Vector3.new(1, 44, 44), glowColor, Enum.Material.Neon)
	pool.Shape = Enum.PartType.Cylinder
	local glow = Instance.new("PointLight")
	glow.Color = glowColor
	glow.Range = 60
	glow.Brightness = 0
	glow.Parent = platform[1].part

	local streaks = {}
	local random = Random.new(layer)
	local colors = { glowColor, accent, Color3.new(1, 1, 1) }
	for index = 1, STREAKS do
		local made = part(Vector3.new(0.22, STREAK_STUDS, 0.22), colors[index % #colors + 1], Enum.Material.Neon)
		made.Transparency = 1
		local angle, reach = random:NextNumber(0, 2 * math.pi), random:NextNumber(PLATFORM_STUDS * 0.6, 24)
		table.insert(streaks, {
			part = made :: BasePart,
			x = math.cos(angle) * reach,
			z = math.sin(angle) * reach,
			start = random:NextNumber(0, STREAK_REACH * 2),
		})
	end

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
		pool = pool,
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

-- `level` is how bright they are, from 0 to 1.
local function placeStreaks(set: Set, plot: CFrame, y: number, level: number)
	local climbed = os.clock() * STREAK_SPEED
	for _, streak in set.streaks do
		local up = (streak.start + climbed) % (STREAK_REACH * 2) - STREAK_REACH
		streak.part.CFrame = plot * CFrame.new(MIDDLE_X + streak.x, y + up, PLATFORM_Z + streak.z)
		streak.part.Transparency = 1 - 0.75 * level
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
	task.wait(SHUDDER_SECONDS + RUMBLE_SECONDS)
	Store.setCinematic({ layer = layer, stage = "ride" })
	task.wait(FADE_SECONDS)
	land(plotIndex, layer)
	task.wait(0.2)
	Store.setCinematic({ layer = layer, stage = "arrive" })
	celebrate(cash)
	task.wait(ARRIVE_SECONDS)
end

-- The decorations of a layer's caves near a point, which are only for show and so are often not solid.
local function caveParts(layer: number, near: Vector3): { BasePart }
	local found: { BasePart } = {}
	local dressing = workspace:FindFirstChild("CaveProps")
	if dressing == nil then
		return found
	end
	for _, folder in dressing:GetChildren() do
		local name = folder.Name
		if name:sub(-#`Layer{layer}`) ~= `Layer{layer}` and name:sub(-#`Floor{layer}`) ~= `Floor{layer}` then
			continue
		end
		for _, part in folder:GetDescendants() do
			if
				part:IsA("BasePart")
				and part.Transparency < 0.6
				and (part.Position - near).Magnitude < CLEAR_REACH + part.Size.Magnitude / 2
			then
				table.insert(found, part)
			end
		end
	end
	return found
end

-- The way to frame the end of the ride with the least of the cave in the way, all the way from where the camera starts
-- to where it eases back to. `view` places a shot.
local function clearestLow(layer: number, view: (Shot) -> CFrame, skip: { Instance }): Shot
	local shots = { LOW }
	for _, shot in LOW_INSTEAD do
		table.insert(shots, shot)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = skip
	local first = view(LOW)
	local parts = caveParts(layer, first.Position)
	local counts: { number } = {}
	for _, shot in shots do
		local frame = view(shot)
		local target = frame.Position + frame.LookVector * (shot.at - shot.eye).Magnitude
		local count = 0
		for _, eye in { frame.Position, (frame * CFrame.new(0, 0, ARRIVE_BACK_STUDS)).Position } do
			if workspace:Raycast(target, eye - target, params) then
				count += 1
			end
			for _, part in parts do
				if Sight.meets(part.CFrame, part.Size, eye, target, CLEAR_MARGIN) then
					count += 1
				end
			end
		end
		table.insert(counts, count)
		if count == 0 then
			break
		end
	end
	return shots[ShotChoice.pick(counts) or 1]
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
	-- The camera moves with the platform.
	local function view(shot: Shot, y: number): CFrame
		local middle = Vector3.new(MIDDLE_X, y, PLATFORM_Z)
		return CFrame.lookAt(plot * (middle + shot.eye), plot * (middle + shot.at))
	end
	local function between(from: Shot, to: Shot, t: number): Shot
		return { eye = from.eye:Lerp(to.eye, t), at = from.at:Lerp(to.at, t) }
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
	local function placePool(y: number, level: number)
		set.pool.CFrame = plot * CFrame.new(MIDDLE_X, y, PLATFORM_Z) * CFrame.Angles(0, 0, math.pi / 2)
		set.pool.Transparency = 1 - 0.8 * level
	end

	local function run()
		local top, bottom = floorAbove + 1, floorBelow + 1
		local doorsY = floorAbove + DOORS_Y
		placeDoors(set, plot, doorsY, 0)
		placePlatform(set, plot, top)
		placePool(doorsY - 6, 1)

		-- The floor rumbles under them, then as seen from over the doors.
		Store.setCinematic({ layer = layer, stage = "rumble" })
		Cues.play("Rumble")
		over(SHUDDER_SECONDS, function(t)
			Shake.setRumble(0.3 + 0.3 * t)
		end)
		camera.CameraType = Enum.CameraType.Scriptable
		over(RUMBLE_SECONDS, function(t)
			Shake.setRumble(0.55 + 0.35 * t)
			carry(top)
			-- A crack of light.
			placeDoors(set, plot, doorsY, 0.02 * t)
			set.glow.Brightness = 3 * t
			camera.CFrame = view(between(HIGH, CLOSE, 0.25 * smooth(t)), top)
		end)

		-- The doors split, and the light floods up.
		Store.setCinematic({ layer = layer, stage = "ride" })
		Cues.play("Breakthrough", nil)
		Shake.setRumble(0)
		Shake.add(1)
		set.shards:Emit(70)
		over(SPLIT_SECONDS, function(t)
			carry(top)
			placeDoors(set, plot, doorsY, 0.02 + 0.98 * smooth(t))
			placeStreaks(set, plot, top, t)
			camera.CFrame = view(between(HIGH, CLOSE, 0.25 + 0.75 * smooth(t)), top)
			camera.FieldOfView = fieldBefore + (RIDE_FIELD_OF_VIEW - fieldBefore) * 0.5 * smooth(t)
		end)

		-- Down. The camera only starts to turn to the end of the ride halfway, once the cave below is dressed, so that is
		-- when it picks how to frame it, with the least of the cave in the way.
		local character = Players.LocalPlayer.Character
		local skip: { Instance } = if character then { set.folder, character } else { set.folder }
		local low: Shot? = nil
		local function frameLow(): Shot
			local before = low
			if before then
				return before
			end
			local chosen = clearestLow(layer, function(shot: Shot): CFrame
				return view(shot, bottom)
			end, skip)
			low = chosen
			return chosen
		end
		Cues.play("Ride")
		over(RIDE_SECONDS, function(t)
			local way = smooth(t)
			local y = top + (bottom - top) * way
			carry(y)
			placeStreaks(set, plot, y, math.min(1, 4 * (1 - t)))
			placePool(math.min(doorsY - 6, y - 24), 1 - way)
			camera.CFrame = view(between(CLOSE, if t < 0.4 then LOW else frameLow(), smooth(2 * t - 0.9)), y)
			local wide = if t < 0.5 then 0.5 + t else 2 * (1 - t)
			camera.FieldOfView = fieldBefore + (RIDE_FIELD_OF_VIEW - fieldBefore) * wide
			Shake.setRumble(0.4 * math.sin(math.pi * t))
		end)

		-- There.
		Shake.setRumble(0)
		Shake.add(0.7)
		set.shards:Emit(90)
		camera.FieldOfView = fieldBefore
		Store.setCinematic({ layer = layer, stage = "arrive" })
		celebrate(cash)
		over(ARRIVE_SECONDS, function(t)
			carry(bottom)
			camera.CFrame = view(frameLow(), bottom) * CFrame.new(0, 0, ARRIVE_BACK_STUDS * smooth(t))
		end)

		-- Over to the player, seen from behind.
		local standing = land(plotIndex, layer)
		local behind = standing * CFrame.new(BEHIND)
		camera.CFrame = CFrame.lookAt(behind.Position, standing.Position + Vector3.yAxis * 2)
		camera.CameraType = Enum.CameraType.Custom
		-- The title stays up a little longer.
		task.wait(HANDOVER_SECONDS)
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

-- Plays it for a layer that has just opened, with the cash it came with. When more layers open while it plays (a jump
-- of several at once), the player ends up on the deepest of them.
function Breakthrough.play(layer: number, cash: number)
	local plotIndex = SimClient.localPlot()
	if plotIndex == nil then
		return
	end
	if isPlaying then
		deepestWaiting = math.max(deepestWaiting or 0, layer)
		return
	end
	isPlaying = true
	if Comfort.still() then
		fade(plotIndex, layer, cash)
	else
		ride(plotIndex, layer, cash)
	end
	local deeper = deepestWaiting
	deepestWaiting = nil
	if deeper and deeper > layer then
		land(plotIndex, deeper)
	end
	Store.setCinematic(nil)
	isPlaying = false
end

return Breakthrough
