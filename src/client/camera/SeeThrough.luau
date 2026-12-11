--!strict
-- Fades out whatever comes between the camera and the player: their buildings, and the decorations of the cave. Roblox's
-- own camera only gets out of the way of things that are solid, and most of these aren't.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Sight = require(script.Parent.Sight)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local SeeThrough = {}

local LOOK_SECONDS = 0.08
local FADE_SECONDS = 0.15
local FADED = 0.82
-- How often the decorations are listed again, as the world's floors come and go.
local LIST_SECONDS = 1.5
-- Anything lower than this can't hide much, and nothing that's built is taller.
local LOW_STUDS = 2.2
local TALL_STUDS = 16
-- How near to the line from the camera to the player counts as in the way.
local MARGIN = 1.2
-- From one point along the line to the next, looking for buildings.
local STRIDE = 2
-- A decoration that's smaller than this isn't worth fading.
local LEAST_STUDS = 3

type Prop = { part: BasePart, reach: number }
-- Something that is at least partly faded.
type Fade = { parts: { BasePart }, level: number, wanted: boolean }

local fades: { [Instance]: Fade } = {}
local props: { Prop } = {}
local listedFor = ""
local listedAt = -math.huge
local lookedAt = 0

local function blocks(part: BasePart, from: Vector3, to: Vector3): boolean
	return Sight.meets(part.CFrame, part.Size, from, to, MARGIN)
end

-- The decorations of the floor that the player is on.
local function listProps(plotIndex: number?, floor: number?)
	local key = `{plotIndex} {floor}`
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
	end
	for _, root in roots :: { [number]: Instance } do
		for _, part in root:GetDescendants() do
			if
				part:IsA("BasePart")
				and not part.CanCollide
				and part.Transparency < 0.6
				and part.Size.Y > LOW_STUDS
				and part.Size.Magnitude > LEAST_STUDS
			then
				table.insert(props, { part = part, reach = part.Size.Magnitude / 2 + MARGIN })
			end
		end
	end
end

local function want(key: Instance, parts: { BasePart })
	local fade = fades[key]
	if fade == nil then
		-- Something else hides these.
		if #parts == 0 or parts[1].LocalTransparencyModifier > 0 then
			return
		end
		fade = { parts = parts, level = 0, wanted = true }
		fades[key] = fade
	end
	fade.wanted = true
end

local function wantBuildings(plotIndex: number, floor: number, from: Vector3, to: Vector3)
	local world = SimClient.world()
	local away = to - from
	local seen: { [number]: boolean } = {}
	for along = 0, away.Magnitude, STRIDE do
		local point = from + away.Unit * along
		local height = point.Y - WorldConfig.floorY(floor)
		local onFloor, x, z = WorldConfig.worldToCell(plotIndex, point)
		if onFloor ~= floor or x == nil or z == nil or height > TALL_STUDS then
			continue
		end
		for cellX = x - 1, x + 1 do
			for cellZ = z - 1, z + 1 do
				local building = world:buildingAt(plotIndex, floor, cellX, cellZ)
				if building == nil or building.id < 0 or seen[building.id] then
					continue
				end
				seen[building.id] = true
				local model = FactoryView.buildingModel(plotIndex, building.id)
				if model == nil then
					continue
				end
				local parts: { BasePart } = {}
				local isInTheWay = false
				for _, part in model:GetChildren() do
					if part:IsA("BasePart") then
						table.insert(parts, part)
						local size = part.Size
						if math.max(size.X, size.Y, size.Z) > LOW_STUDS and not isInTheWay then
							isInTheWay = blocks(part, from, to)
						end
					end
				end
				if isInTheWay then
					want(model, parts)
				end
			end
		end
	end
end

local function look()
	for _, fade in fades do
		fade.wanted = false
	end
	local camera = workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	if camera == nil or root == nil or Store.cinematic() then
		return
	end
	local plotIndex, floor = WorldConfig.locate(root.Position)
	listProps(plotIndex, floor)
	if plotIndex == nil or floor == nil then
		return
	end
	local from = camera.CFrame.Position
	for _, offset in { 1.5, -1.5 } do
		local to = root.Position + Vector3.yAxis * offset
		if SimClient.isSubscribed(plotIndex) then
			wantBuildings(plotIndex, floor, from, to)
		end
		for _, prop in props do
			if Sight.nears(prop.part.Position, prop.reach, from, to) and blocks(prop.part, from, to) then
				want(prop.part, { prop.part })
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
	for key, fade in fades do
		local step = dt / FADE_SECONDS
		local level = math.clamp(fade.level + (if fade.wanted then step else -step), 0, 1)
		if level ~= fade.level then
			fade.level = level
			for _, part in fade.parts do
				part.LocalTransparencyModifier = FADED * level
			end
		end
		if (level == 0 and not fade.wanted) or key.Parent == nil then
			fades[key] = nil
		end
	end
end

function SeeThrough.start()
	RunService.PreRender:Connect(frame)
end

return SeeThrough
