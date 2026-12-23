--!strict
-- Dresses the caves in view with what src/shared/Scenery lists: the layer the player is in and the ones either side of
-- it, with the small things and the lights only on the floor the player is on. It goes by the player rather than the
-- camera (see camera/Viewer), and a plot's small things and lights stay a little past the reach that brought them in:
-- going by the camera, as it turned, swapped them in and out and the lights went off and on. From up on the Top Level,
-- where the Star Beacons and the event stage are, only the big things of layer 1 show, as little more of the caves can
-- be seen from there. Only for show, so each client has its own.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Kit = require(ReplicatedStorage.Shared.Kit)
local Scenery = require(ReplicatedStorage.Shared.Scenery)
local Viewer = require(script.Parent.Parent.camera.Viewer)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

local CaveProps = {}

local CHECK_SECONDS = 0.25
-- How many layers up and down are dressed.
local LAYERS = 1
local LANTERN_LIGHT = Color3.fromHex("#ffd071")
-- The small things show on floors whose open edge is within this many studs of the player, not counting height, and
-- once shown go when it's this much further.
local PLOT_REACH = 130
local PLOT_KEEP = 25
-- The camera is up on the Top Level this far over its deck.
local RIM_STUDS = 2

-- What is on show, by plot or corner, and layer.
type Shown = { folder: Folder, near: boolean }

-- Where a piece stands, turned, leaned and hung as it says.
local function frameOf(origin: CFrame, piece: Scenery.Piece): CFrame
	local at = origin * CFrame.new(piece.x, piece.y, piece.z) * CFrame.Angles(0, piece.yaw, 0)
	if piece.tilt then
		at *= CFrame.Angles(piece.tilt, 0, 0)
	end
	if piece.flip then
		at *= CFrame.Angles(math.pi, 0, 0)
	end
	if piece.roll then
		at *= CFrame.Angles(0, 0, math.pi)
	end
	return at
end

local function draw(parent: Instance, origin: CFrame, layer: number, pieces: { Scenery.Piece }, near: boolean)
	for _, piece in pieces do
		if near or not piece.near then
			local at = frameOf(origin, piece)
			local parts = Kit.place(parent, piece.model, at, {
				scale = Vector3.new(piece.scaleX, piece.scaleY, piece.scaleZ),
				tint = Kit.rock(layer, piece.shade),
			})
			local floating = parts.Bob
			if floating then
				CollectionService:AddTag(floating, "WorldBob")
			end
			for _, part in parts do
				if piece.spin then
					-- About the piece's own up axis, through its origin.
					part.PivotOffset = part.CFrame:ToObjectSpace(at)
					part:SetAttribute("SpinSpeed", piece.spin)
					part:SetAttribute("SpinAxis", Vector3.yAxis)
					CollectionService:AddTag(part, "WorldSpin")
				elseif piece.bob and part ~= floating then
					part:SetAttribute("BobAxis", part.CFrame:VectorToObjectSpace(Vector3.yAxis))
					part:SetAttribute("BobMin", -piece.bob)
					part:SetAttribute("BobMax", piece.bob)
					CollectionService:AddTag(part, "WorldBob")
				end
			end
			local lit = parts.Glow
			-- Lights only matter close up, and each one costs an instance.
			if lit and piece.light and near then
				local light = Instance.new("PointLight")
				light.Color = if piece.light == "lantern" then LANTERN_LIGHT else Kit.colors(layer).glow
				light.Range = piece.range or 30
				light.Brightness = 0.7
				light.Parent = lit
			end
		end
	end
end

-- The corner of the shaft before a plot, at a layer's floor, looking at the shaft's axis.
local function cornerFrame(index: number, layer: number): CFrame
	local angle = (index - 0.5) * 2 * math.pi / WorldConfig.PLOT_COUNT
	local distance = WorldConfig.CORNER_APOTHEM
	local position = Vector3.new(math.sin(angle) * distance, WorldConfig.floorY(layer), math.cos(angle) * distance)
	return CFrame.new(position) * CFrame.Angles(0, angle, 0)
end

function CaveProps.start()
	local root = Instance.new("Folder")
	root.Name = "CaveProps"
	root.Parent = workspace
	local plots = workspace:WaitForChild("World"):WaitForChild("Plots")

	local shown: { [string]: Shown } = {}
	-- Shows or hides one, or leaves it as it is.
	local function set(key: string, wanted: boolean, near: boolean, build: (folder: Folder) -> ())
		local now: Shown? = shown[key]
		if now and (not wanted or now.near ~= near) then
			now.folder:Destroy()
			shown[key] = nil
			now = nil
		end
		if wanted and not now then
			local folder = Instance.new("Folder")
			folder.Name = key
			build(folder)
			folder.Parent = root
			shown[key] = { folder = folder, near = near }
		end
	end

	local function refresh(eye: Vector3)
		-- Layer 0 is the Top Level, where only layer 1 is near and nothing is close at hand.
		local layer = if eye.Y >= WorldConfig.RIM_Y + RIM_STUDS then 0 else WorldConfig.layerOfY(eye.Y)
		for index = 1, WorldConfig.PLOT_COUNT do
			local plot = plots:FindFirstChild(`Plot{index}`)
			local unlocked: any = plot and plot:GetAttribute("UnlockedFloors")
			local open = if type(unlocked) == "number" then unlocked else 0
			-- From the middle of the open edge.
			local middle = WorldConfig.plotCFrame(index)
				* Vector3.new(WorldConfig.FLOOR_SIZE / 2, 0, WorldConfig.FLOOR_SIZE)
			local away = Vector3.new(eye.X - middle.X, 0, eye.Z - middle.Z).Magnitude
			for floor = 1, WorldConfig.LAYER_COUNT do
				local isNear = math.abs(floor - layer) <= LAYERS
				local key = `Plot{index}Floor{floor}`
				local was = shown[key]
				local reach = if was and was.near then PLOT_REACH + PLOT_KEEP else PLOT_REACH
				local isHere = floor == layer and away < reach
				set(key, isNear and floor <= open, isHere, function(folder)
					local origin = WorldConfig.floorOrigin(index, floor)
					draw(folder, origin, floor, Scenery.props(index, floor), isHere)
				end)
				set(`Corner{index}Layer{floor}`, isNear, false, function(folder)
					draw(folder, cornerFrame(index, floor), floor, Scenery.corner(floor, index), false)
				end)
			end
		end
	end

	local elapsed = CHECK_SECONDS
	RunService.Heartbeat:Connect(FrameProbe.wrap("world.CaveProps", function(dt)
		elapsed += dt
		local eye = Viewer.point()
		if elapsed >= CHECK_SECONDS and eye then
			elapsed = 0
			refresh(eye)
		end
	end))
end

return CaveProps
