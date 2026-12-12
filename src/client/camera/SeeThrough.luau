--!strict
-- Fades out whatever comes between the camera and the player: their buildings, and the decorations of the cave. Roblox's
-- own camera only gets out of the way of things that are solid, and most of these aren't. A building only fades to a
-- ghost: its base stays solid, it gets an outline, and the arrow out of its front shows, so it never looks missing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local Machines = require(script.Parent.Parent.factory.Machines)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Sight = require(script.Parent.Sight)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local SeeThrough = {}

local LOOK_SECONDS = 0.08
local FADE_SECONDS = 0.15
local FADED = 0.82
-- How far a building fades: enough to see past, not so far that it looks gone.
local GHOST = 0.6
local OUTLINE = Color3.fromHex("#f4ff3b")
-- A box rather than a Highlight: Highlights skip parts that are faded with LocalTransparencyModifier.
local OUTLINE_STUDS = 0.1
-- Parts no taller than this, at the bottom of a building, are its base and don't fade.
local BASE_STUDS = 1.4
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
-- In a cinematic shot, how far in front of the lens a decoration is faded out of the way.
local LENS_STUDS = 30
-- How far short of a shot's target the line stops, so that what the target sits on, such as a belt, stays.
local AIM_SHORT_STUDS = 3

type Prop = { part: BasePart, reach: number }
-- Something that is at least partly faded, as far as `most` at the most.
type Fade = { parts: { BasePart }, level: number, wanted: boolean, most: number, outline: SelectionBox? }

local fades: { [Instance]: Fade } = {}
local props: { Prop } = {}
local listedFor = ""
local listedAt = -math.huge
local lookedAt = 0
-- What a camera shot is pointed at, when it isn't the player: what comes between it and the camera gets out of the way.
local aimedAt: Vector3? = nil

local function blocks(part: BasePart, from: Vector3, to: Vector3): boolean
	return Sight.meets(part.CFrame, part.Size, from, to, MARGIN)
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
			then
				table.insert(props, { part = part, reach = part.Size.Magnitude / 2 + MARGIN })
			end
		end
	end
end

local spareOutlines: { SelectionBox } = {}
-- Where the outlines are kept. Not in their buildings: a building that's removed or redrawn takes its children with
-- it, and an outline that went with it can't be used again.
local outlines: Folder? = nil

local function outlineHolder(): Folder
	local holder = outlines
	if holder == nil or holder.Parent == nil then
		local made = Instance.new("Folder")
		made.Name = "SeeThroughOutlines"
		made.Parent = workspace
		outlines = made
		return made
	end
	return holder
end

local function want(key: Instance, parts: { BasePart }, isBuilding: boolean?)
	local fade = fades[key]
	if fade == nil then
		-- Something else hides these.
		if #parts == 0 or parts[1].LocalTransparencyModifier > 0 then
			return
		end
		fade = { parts = parts, level = 0, wanted = true, most = if isBuilding then GHOST else FADED }
		fades[key] = fade
		if isBuilding then
			local outline = table.remove(spareOutlines) or Instance.new("SelectionBox")
			outline.Name = "SeeThrough"
			outline.Color3 = OUTLINE
			outline.LineThickness = OUTLINE_STUDS
			outline.SurfaceTransparency = 1
			outline.Transparency = 1
			outline.Adornee = key
			outline.Parent = outlineHolder()
			fade.outline = outline
			Machines.setFaded(key, true)
		end
	end
	fade.wanted = true
end

local function forget(key: Instance, fade: Fade)
	fades[key] = nil
	local outline = fade.outline
	if outline then
		outline.Adornee = nil
		outline.Parent = nil
		table.insert(spareOutlines, outline)
		Machines.setFaded(key, false)
	end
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
				local ground = WorldConfig.floorY(floor)
				for _, part in model:GetChildren() do
					if part:IsA("BasePart") then
						local size = part.Size
						local isBase = size.Y <= BASE_STUDS and part.Position.Y - ground < BASE_STUDS
						if not isBase then
							table.insert(parts, part)
						end
						if math.max(size.X, size.Y, size.Z) > LOW_STUDS and not isInTheWay then
							isInTheWay = blocks(part, from, to)
						end
					end
				end
				if isInTheWay then
					want(model, parts, true)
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
				want(prop.part, { prop.part })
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
	for _, to in ends do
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
				part.LocalTransparencyModifier = fade.most * level
			end
			if fade.outline then
				fade.outline.Transparency = 1 - 0.9 * level
			end
		end
		if (level == 0 and not fade.wanted) or key.Parent == nil then
			forget(key, fade)
		end
	end
end

-- Points the fading at something other than the player, for a shot that looks at it; nil goes back to the player.
function SeeThrough.aim(target: Vector3?)
	aimedAt = target
end

function SeeThrough.start()
	RunService.PreRender:Connect(frame)
end

return SeeThrough
