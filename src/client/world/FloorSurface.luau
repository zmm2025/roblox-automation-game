--!strict
-- Draws the open floors of the layer the player is in with the relief src/shared/FloorSurface lays out: stones, turf,
-- facets, column tops, panels or tiles with seams between them. While a floor is drawn, the server's flat floor, the slab
-- under it and its flat pattern are hidden on this client only; they stay as they are everywhere else and still take the player's feet,
-- clicks and the build tools' rays, as none of these parts can be hit. Only for show, so each client has its own.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FloorSurface = require(ReplicatedStorage.Shared.FloorSurface)
local Kit = require(ReplicatedStorage.Shared.Kit)
local Viewer = require(script.Parent.Parent.camera.Viewer)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

local Surface = {}

local CHECK_SECONDS = 0.25
-- The marks fade under the build grid with the server's pattern, see FloorGrid.
local PATTERN_TAG = "BuildFloorPattern"
local PULSE_TAG = "WorldPulse"
local QUARTER = math.pi / 2

type Shown = {
	folder: Folder,
	-- The server's parts hidden while it shows.
	hidden: { BasePart },
	added: RBXScriptConnection,
}

-- A layer's colour by name, or a "#rrggbb" one.
local function named(layer: number, name: string): Color3
	local colors: { [string]: Color3 } = Kit.colors(layer) :: any
	return colors[name] or Color3.fromHex(name)
end

-- How light the slab between two floors is, as the server builds it.
local SLAB_SHADE = 0.35

local function colorOf(layer: number, slab: FloorSurface.Slab): Color3
	local color = if slab.color == "below"
		then Kit.rock(math.min(layer + 1, WorldConfig.LAYER_COUNT), SLAB_SHADE)
		else named(layer, slab.color)
	if slab.mix and slab.mixBy then
		color = color:Lerp(named(layer, slab.mix), slab.mixBy)
	end
	if slab.shade ~= 0 then
		-- Lighter or darker without going grey: darker is a little richer, lighter a little paler.
		local h, s, v = color:ToHSV()
		v = math.clamp(v * (1 + slab.shade), 0, 1)
		s = math.clamp(s * (1 - slab.shade * 0.3), 0, 1)
		color = Color3.fromHSV(h, s, v)
	end
	return color
end

function Surface.pattern(part: BasePart, plotIndex: number, floor: number, fade: number)
	part:SetAttribute("Plot", plotIndex)
	part:SetAttribute("Floor", floor)
	part:SetAttribute("Shown", part.Transparency)
	part:SetAttribute("Fade", fade)
	CollectionService:AddTag(part, PATTERN_TAG)
end

local function draw(parent: Instance, plotIndex: number, floor: number)
	local origin = WorldConfig.floorOrigin(plotIndex, floor)
	for _, slab in FloorSurface.build(plotIndex, floor) do
		local part: BasePart
		local at = origin * CFrame.new(slab.x, slab.y, slab.z) * CFrame.Angles(0, slab.yaw, 0)
		if slab.model then
			local width = slab.sizeX / 8
			local height = slab.sizeY / 0.4
			local pieces = Kit.place(parent, slab.model, at * CFrame.new(0, -slab.sizeY / 2, 0), {
				tint = colorOf(floor, slab),
				scale = Vector3.new(width, height, width),
			})
			if pieces.Glow then
				if slab.fade then
					Surface.pattern(pieces.Glow, plotIndex, floor, slab.fade)
				else
					pieces.Glow:Destroy()
				end
			end
			continue
		end
		if slab.tilt then
			at *= CFrame.Angles(slab.tilt, 0, 0)
		end
		if slab.shape == "wedge" then
			-- Laid flat: its sloped face turned to one side, so its top is a right triangle.
			part = Instance.new("WedgePart")
			if slab.flip then
				at *= CFrame.Angles(0, math.pi, 0)
			end
			part.CFrame = at * CFrame.Angles(0, 0, QUARTER)
			part.Size = Vector3.new(slab.sizeY, slab.sizeX, slab.sizeZ)
		elseif slab.shape == "cylinder" then
			local cylinder = Instance.new("Part")
			cylinder.Shape = Enum.PartType.Cylinder
			cylinder.CFrame = at * CFrame.Angles(0, 0, QUARTER)
			cylinder.Size = Vector3.new(slab.sizeY, slab.sizeX, slab.sizeZ)
			part = cylinder
		else
			part = Instance.new("Part")
			part.CFrame = at
			part.Size = Vector3.new(slab.sizeX, slab.sizeY, slab.sizeZ)
		end
		part.Name = "Surface"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = (Enum.Material :: any)[slab.material]
		part.Color = colorOf(floor, slab)
		part.Transparency = slab.transparency or 0
		if slab.pulse then
			CollectionService:AddTag(part, PULSE_TAG)
		end
		part.Parent = parent
		if slab.fade then
			Surface.pattern(part, plotIndex, floor, slab.fade)
		end
	end
end

-- Whether a part of the server's floor model is one this replaces: the flat floor, the slab under it, or the flat
-- pattern over the grid.
local function isReplaced(child: Instance): boolean
	if not child:IsA("BasePart") then
		return false
	end
	if child.Name == "Floor" or child.Name == "Slab" then
		return true
	end
	return CollectionService:HasTag(child, PATTERN_TAG) and child:GetAttribute("Plot") ~= nil
end

function Surface.start()
	local root = Instance.new("Folder")
	root.Name = "FloorSurface"
	root.Parent = workspace
	local plots = workspace:WaitForChild("World"):WaitForChild("Plots")

	local shown: { [string]: Shown } = {}

	local function undress(key: string)
		local now = shown[key]
		if now then
			now.added:Disconnect()
			for _, part in now.hidden do
				part.LocalTransparencyModifier = 0
			end
			now.folder:Destroy()
			shown[key] = nil
		end
	end

	-- Draws one floor, once the server's has arrived. Returns whether it did.
	local function dress(key: string, plotIndex: number, floor: number): boolean
		local plot = plots:FindFirstChild(`Plot{plotIndex}`)
		local model = plot and plot:FindFirstChild(`Floor{floor}`)
		if model == nil or model:FindFirstChild("Floor") == nil then
			return false
		end
		local hidden: { BasePart } = {}
		local function hide(child: Instance)
			if isReplaced(child) then
				local part = child :: BasePart
				part.LocalTransparencyModifier = 1
				table.insert(hidden, part)
			end
		end
		for _, child in model:GetChildren() do
			hide(child)
		end
		local folder = Instance.new("Folder")
		folder.Name = key
		draw(folder, plotIndex, floor)
		folder.Parent = root
		shown[key] = { folder = folder, hidden = hidden, added = model.ChildAdded:Connect(hide) }
		return true
	end

	-- Returns whether it drew a floor, as there may be more.
	local function refresh(eye: Vector3): boolean
		local layer = WorldConfig.layerOfY(eye.Y)
		local built = false
		for index = 1, WorldConfig.PLOT_COUNT do
			local plot = plots:FindFirstChild(`Plot{index}`)
			local unlocked: any = plot and plot:GetAttribute("UnlockedFloors")
			local open = if type(unlocked) == "number" then unlocked else 0
			for floor = 1, WorldConfig.LAYER_COUNT do
				local key = `Plot{index}Floor{floor}`
				local wanted = floor == layer and floor <= open
				if not wanted then
					undress(key)
				elseif shown[key] == nil and not built then
					-- One floor at a time, so arriving on a layer doesn't stall a frame.
					built = dress(key, index, floor)
				end
			end
		end
		return built
	end

	local elapsed = CHECK_SECONDS
	RunService.Heartbeat:Connect(FrameProbe.wrap("world.FloorSurface", function(dt)
		elapsed += dt
		local eye = Viewer.point()
		if elapsed >= CHECK_SECONDS and eye then
			elapsed = 0
			if refresh(eye) then
				-- More to draw: the next one on the next frame.
				elapsed = CHECK_SECONDS
			end
		end
	end))
end

return Surface
