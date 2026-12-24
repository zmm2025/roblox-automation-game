--!strict
-- Fades out whatever comes between the camera and the player: machines (see MachineFade), and the decorations of the
-- cave. Roblox's own camera only gets out of the way of things that are solid, and most of these aren't.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local MachineFade = require(script.Parent.MachineFade)
local Sight = require(script.Parent.Sight)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

local SeeThrough = {}

local LOOK_SECONDS = 0.08
local FADE_SECONDS = 0.15
local FADED = 0.82
-- How often the decorations are listed again, as the world's floors come and go.
local LIST_SECONDS = 1.5
-- Anything lower than this can't hide much.
local LOW_STUDS = 2.2
-- How near to the line from the camera to the player counts as in the way.
local MARGIN = 1.2
-- A decoration that's smaller than this isn't worth fading.
local LEAST_STUDS = 3
-- In a cinematic shot, how far in front of the lens a decoration is faded out of the way.
local LENS_STUDS = 30
-- How far short of a shot's target the line stops, so that what the target sits on, such as a belt, stays.
local AIM_SHORT_STUDS = 3
-- Zoomed in nearer than this the camera is as good as in the player's head, and no machine is between them.
local HEAD_STUDS = 3
-- Points all over a character, as the camera sees it: how far to the right of its middle and how far up, in studs. The
-- first is the middle. And how much of it there is in front of its middle.
local BODY = {
	Vector2.new(0, 0),
	Vector2.new(0, 1.7),
	Vector2.new(0, 0.9),
	Vector2.new(-1.1, 0.8),
	Vector2.new(1.1, 0.8),
	Vector2.new(-1.1, -0.3),
	Vector2.new(1.1, -0.3),
	Vector2.new(-0.5, -1.4),
	Vector2.new(0.5, -1.4),
	Vector2.new(0, -2.4),
}
local BODY_STUDS = 1
-- The start of the names of the Core Drill's parts, which is what the cinematic shots are of, so they never fade in one.
local CORE_PARTS = { "Core", "Crown", "Column", "Intake", "Tip" }

type Prop = { part: BasePart, reach: number }
-- A decoration that is at least partly faded.
type Fade = { level: number, wanted: boolean }

local fades: { [BasePart]: Fade } = {}
local props: { Prop } = {}
local listedFor = ""
local listedAt = -math.huge
local lookedAt = 0
-- What a camera shot is pointed at, when it isn't the player: what comes between it and the camera gets out of the way.
local aimedAt: Vector3? = nil

local function blocks(part: BasePart, from: Vector3, to: Vector3): boolean
	return Sight.meets(part.CFrame, part.Size, from, to, MARGIN)
end

local function isCore(part: BasePart): boolean
	for _, name in CORE_PARTS do
		if part.Name:sub(1, #name) == name then
			return true
		end
	end
	return false
end

-- The decorations of the floor that the player is on. In a cinematic shot, which can look along the whole shaft, those
-- at every corner of the shaft on that layer.
local function listProps(plotIndex: number?, floor: number?, everyCorner: boolean)
	local key = `{plotIndex} {floor} {everyCorner}`
	local now = os.clock()
	if key == listedFor and now - listedAt < LIST_SECONDS then
		return
	end
	listedFor, listedAt = key, now
	table.clear(props)
	if plotIndex == nil or floor == nil then
		return
	end
	local roots: { Instance? } = {}
	local plots = workspace:FindFirstChild("World") and (workspace :: any).World:FindFirstChild("Plots")
	local plot = plots and plots:FindFirstChild(`Plot{plotIndex}`)
	roots[1] = plot and plot:FindFirstChild(`Floor{floor}`)
	local factories = workspace:FindFirstChild("Factories")
	local factory = factories and factories:FindFirstChild(`Plot{plotIndex}`)
	local level = factory and factory:FindFirstChild(`Floor{floor}`)
	roots[2] = level and level:FindFirstChild("Props")
	local dressing = workspace:FindFirstChild("CaveProps")
	if dressing then
		-- And the corners of the shaft on either side.
		local before = (plotIndex - 2) % WorldConfig.PLOT_COUNT + 1
		roots[3] = dressing:FindFirstChild(`Plot{plotIndex}Floor{floor}`)
		roots[4] = dressing:FindFirstChild(`Corner{plotIndex}Layer{floor}`)
		roots[5] = dressing:FindFirstChild(`Corner{before}Layer{floor}`)
		if everyCorner then
			for index = 1, WorldConfig.PLOT_COUNT do
				if index ~= plotIndex and index ~= before then
					table.insert(roots, dressing:FindFirstChild(`Corner{index}Layer{floor}`))
				end
			end
		end
	end
	for _, root in roots :: { [number]: Instance } do
		for _, part in root:GetDescendants() do
			if
				part:IsA("BasePart")
				and not part.CanCollide
				and part.Transparency < 0.6
				and part.Size.Y > LOW_STUDS
				and part.Size.Magnitude > LEAST_STUDS
				and not (everyCorner and isCore(part))
			then
				table.insert(props, { part = part, reach = part.Size.Magnitude / 2 + MARGIN })
			end
		end
	end
end

local function want(part: BasePart)
	local fade = fades[part]
	if fade == nil then
		-- Something else hides it.
		if part.LocalTransparencyModifier > 0 then
			return
		end
		fade = { level = 0, wanted = true }
		fades[part] = fade
	end
	fade.wanted = true
end

-- Finds the machines in the way of the player's view of their character.
local function lookPast(plotIndex: number, floor: number, camera: Camera, root: BasePart)
	local eye, size = camera.CFrame, camera.ViewportSize
	local body = table.create(#BODY)
	for index, at in BODY do
		body[index] = root.Position + eye.RightVector * at.X + Vector3.yAxis * at.Y
	end
	local high = math.tan(math.rad(camera.FieldOfView) / 2)
	MachineFade.look(plotIndex, floor, {
		eye = eye,
		depth = eye:PointToObjectSpace(root.Position).Z * -1 - BODY_STUDS,
		wide = high * size.X / size.Y,
		high = high,
	}, body)
end

local function look()
	for _, fade in fades do
		fade.wanted = false
	end
	MachineFade.clear()
	local camera = workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	if camera == nil or root == nil then
		return
	end
	local from = camera.CFrame.Position
	if Store.cinematic() then
		-- The shot is framed on purpose: only what fills the lens gets out of the way. The player can be off their plot
		-- by now, riding down the shaft, so it's the floor that the camera is at.
		local plotIndex = SimClient.localPlot()
		listProps(plotIndex, WorldConfig.layerOfY(from.Y), true)
		local ahead = from + camera.CFrame.LookVector * LENS_STUDS
		for _, prop in props do
			if Sight.nears(prop.part.Position, prop.reach, from, ahead) and blocks(prop.part, from, ahead) then
				want(prop.part)
			end
		end
		return
	end
	local aim = aimedAt
	local plotIndex, floor = WorldConfig.locate(aim or root.Position)
	listProps(plotIndex, floor, false)
	if plotIndex == nil or floor == nil then
		return
	end
	-- Either the thing the camera is pointed at, stopping short of what it sits on, or the top and bottom of the player.
	local ends: { Vector3 } = if aim
		then { aim + (from - aim).Unit * AIM_SHORT_STUDS }
		else { root.Position + Vector3.yAxis * 1.5, root.Position - Vector3.yAxis * 1.5 }
	local apart = aim ~= nil or (from - root.Position).Magnitude > HEAD_STUDS
	if apart and SimClient.isSubscribed(plotIndex) then
		if aim then
			MachineFade.between(plotIndex, floor, from, ends[1])
		else
			lookPast(plotIndex, floor, camera, root)
		end
	end
	for _, to in ends do
		for _, prop in props do
			if Sight.nears(prop.part.Position, prop.reach, from, to) and blocks(prop.part, from, to) then
				want(prop.part)
			end
		end
	end
end

local function frame(dt: number)
	local now = os.clock()
	if now - lookedAt >= LOOK_SECONDS then
		lookedAt = now
		look()
	end
	for part, fade in fades do
		local step = dt / FADE_SECONDS
		local level = math.clamp(fade.level + (if fade.wanted then step else -step), 0, 1)
		if level ~= fade.level then
			fade.level = level
			part.LocalTransparencyModifier = FADED * level
		end
		if (level == 0 and not fade.wanted) or part.Parent == nil then
			fades[part] = nil
		end
	end
	local began = FrameProbe.mark()
	MachineFade.frame(dt)
	FrameProbe.add("camera.SeeThrough/machines", began)
end

-- Points the fading at something other than the player, for a shot that looks at it; nil goes back to the player.
function SeeThrough.aim(target: Vector3?)
	aimedAt = target
end

function SeeThrough.start()
	RunService.PreRender:Connect(FrameProbe.wrap("camera.SeeThrough", frame))
end

return SeeThrough
