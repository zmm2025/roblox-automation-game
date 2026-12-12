--!strict
-- Keeps the camera inside the cave of the floor the player is on: never through its back or side walls, its floor, or
-- the slab over it. Out over the open shaft it can go where it likes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Store = require("../state/Store")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Clamp = {}

-- How near the camera may come to a wall, the floor and the ceiling, in studs.
local MARGIN = 2.5

local function clamp()
	local camera = workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	if camera == nil or root == nil or camera.CameraType ~= Enum.CameraType.Custom or Store.cinematic() then
		return
	end
	local plotIndex, floor = WorldConfig.locate(root.Position)
	if plotIndex == nil or floor == nil then
		return
	end
	local frame = camera.CFrame
	local x, y, z = WorldConfig.worldToPlotXYZ(plotIndex, frame.Position)
	local size = WorldConfig.FLOOR_SIZE
	if z >= size then
		return
	end
	local bottom = -(floor - 1) * WorldConfig.FLOOR_HEIGHT
	local top = bottom + WorldConfig.FLOOR_HEIGHT - WorldConfig.SLAB_THICKNESS
	local inX = math.clamp(x, MARGIN, size - MARGIN)
	local inY = math.clamp(y, bottom + MARGIN, top - MARGIN)
	local inZ = math.max(z, MARGIN)
	if inX == x and inY == y and inZ == z then
		return
	end
	local worldX, worldY, worldZ = WorldConfig.plotToWorldXYZ(plotIndex, inX, inY, inZ)
	camera.CFrame = CFrame.new(worldX, worldY, worldZ) * frame.Rotation
end

function Clamp.start()
	RunService:BindToRenderStep("DeepbeltCameraClamp", Enum.RenderPriority.Camera.Value + 1, clamp)
end

return Clamp
