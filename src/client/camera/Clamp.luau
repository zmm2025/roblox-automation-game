--!strict
-- Keeps the camera inside the cave of the floor the player is on: never through its rock walls, its floor, or the slab
-- over it. Out over the open shaft it can go where it likes.
--
-- The room goes all the way to the rock, gallery and all, and it counts wherever the player stands in that cave. It
-- used to stop at the edge of the build grid, so a player walking along a wall stepped in and out of it and the camera
-- jumped back and forth between two places.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CaveBox = require(script.Parent.CaveBox)
local Scenery = require(ReplicatedStorage.Shared.Scenery)
local Store = require("../state/Store")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

local Clamp = {}

-- How near the camera may come to a wall, the floor and the ceiling, in studs.
local MARGIN = 2.5

-- The plot and floor whose cave a point is in, gallery included.
local function caveOf(position: Vector3): (number?, number?)
	local floor = WorldConfig.floorOfY(position.Y)
	if floor < 1 or floor > WorldConfig.LAYER_COUNT then
		return nil, nil
	end
	for plotIndex = 1, WorldConfig.PLOT_COUNT do
		local x, _, z = WorldConfig.worldToPlotXYZ(plotIndex, position)
		if CaveBox.holds(Clamp.room(floor), x, z) then
			return plotIndex, floor
		end
	end
	return nil, nil
end

-- The room on a floor.
function Clamp.room(floor: number): CaveBox.Room
	local bottom = -(floor - 1) * WorldConfig.FLOOR_HEIGHT
	return {
		size = WorldConfig.FLOOR_SIZE,
		wall = Scenery.WALL_FACE,
		bottom = bottom,
		top = bottom + WorldConfig.FLOOR_HEIGHT - WorldConfig.SLAB_THICKNESS,
		margin = MARGIN,
	}
end

local function clamp()
	local camera = workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	if camera == nil or root == nil or camera.CameraType ~= Enum.CameraType.Custom or Store.cinematic() then
		return
	end
	local plotIndex, floor = caveOf(root.Position)
	if plotIndex == nil or floor == nil then
		return
	end
	local frame = camera.CFrame
	local x, y, z = WorldConfig.worldToPlotXYZ(plotIndex, frame.Position)
	local inX, inY, inZ = CaveBox.clamp(Clamp.room(floor), x, y, z)
	if inX == x and inY == y and inZ == z then
		return
	end
	local worldX, worldY, worldZ = WorldConfig.plotToWorldXYZ(plotIndex, inX, inY, inZ)
	camera.CFrame = CFrame.new(worldX, worldY, worldZ) * frame.Rotation
end

function Clamp.start()
	RunService:BindToRenderStep(
		"DeepbeltCameraClamp",
		Enum.RenderPriority.Camera.Value + 1,
		FrameProbe.wrap("camera.Clamp", clamp)
	)
end

return Clamp
