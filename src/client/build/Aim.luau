--!strict
-- Where the player is pointing.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local GridRay = require(script.Parent.Parent.factory.GridRay)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Viewport = require("../ui/Viewport")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

-- Further than this from the player, they're looking at the horizon rather than the floor.
local REACH_STUDS = 260
-- In the names of Roblox's thumbsticks.
local STICK = "Thumbstick"

local Aim = {}

-- The player's plot and the floor of it that they're on, if they're on one they can build on.
function Aim.standing(): (number?, number?)
	local plotIndex = SimClient.localPlot()
	local character = Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	if plotIndex == nil or root == nil or not SimClient.isSubscribed(plotIndex) then
		return nil, nil
	end
	local floor = WorldConfig.worldToCell(plotIndex, root.Position)
	local info = SimClient.plotInfo(plotIndex)
	if floor == nil or info == nil or floor > info.unlockedFloors then
		return nil, nil
	end
	return plotIndex, floor
end

-- The middle of the screen, and the mouse, in the viewport's pixels.
function Aim.centre(): Vector2
	-- A Studio capture that lays the UI out for a smaller screen in the top left aims at the middle of that.
	local pretend = Viewport.pretend()
	return if pretend then pretend / 2 else workspace.CurrentCamera.ViewportSize / 2
end

function Aim.mouse(): Vector2
	return UserInputService:GetMouseLocation()
end

-- A touch, in the viewport's pixels.
function Aim.touch(input: InputObject): Vector2
	return Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()
end

local function objectsAt(point: Vector2): { GuiObject }
	local gui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local at = point - GuiService:GetGuiInset()
	return if gui then gui:GetGuiObjectsAtPosition(at.X, at.Y) :: any else {}
end

-- Whether a button or a panel is under a point.
function Aim.isOverUi(point: Vector2): boolean
	for _, object in objectsAt(point) do
		if object.Active and not string.find(object.Name, STICK) then
			return true
		end
	end
	return false
end

-- Whether a point is where a touch moves the character.
function Aim.isOverStick(point: Vector2): boolean
	for _, object in objectsAt(point) do
		if string.find(object.Name, STICK) then
			return true
		end
	end
	return false
end

function Aim.ray(point: Vector2): Ray
	local ray = workspace.CurrentCamera:ViewportPointToRay(point.X, point.Y)
	return Ray.new(ray.Origin, ray.Direction)
end

-- Where a ray meets a floor of a plot, in cells with fractions: past the edges too. Nil when it doesn't.
function Aim.cell(plotIndex: number, floor: number, ray: Ray): (number?, number?)
	local direction = ray.Direction
	if direction.Y > -0.01 then
		return nil, nil
	end
	local along = (WorldConfig.floorY(floor) - ray.Origin.Y) / direction.Y
	if along <= 0 or along * direction.Magnitude > REACH_STUDS then
		return nil, nil
	end
	local x, _, z = WorldConfig.worldToPlotXYZ(plotIndex, ray.Origin + direction * along)
	return x / WorldConfig.CELL, z / WorldConfig.CELL
end

-- The cell of the Core nearest to `near`, when a ray meets the Core's column on a floor. Pointing at its tall middle
-- meets the floor far behind it, so a belt dragged there is meant for the Core all the same.
function Aim.core(plotIndex: number, floor: number, ray: Ray, near: { x: number, z: number }): (number?, number?)
	local rect = WorldConfig.CORE
	local width, depth = rect.x1 - rect.x0 + 1, rect.z1 - rect.z0 + 1
	local corner = WorldConfig.cellToWorld(plotIndex, floor, rect.x0 - 0.5, rect.z0 - 0.5)
	local size = Vector3.new(
		width * WorldConfig.CELL,
		WorldConfig.FLOOR_HEIGHT - WorldConfig.SLAB_THICKNESS,
		depth * WorldConfig.CELL
	)
	local along = GridRay.box(
		corner:PointToObjectSpace(ray.Origin) :: any,
		corner:VectorToObjectSpace(ray.Direction) :: any,
		size :: any
	)
	if along == nil then
		return nil, nil
	end
	return math.clamp(near.x, rect.x0, rect.x1) + 0.5, math.clamp(near.z, rect.z0, rect.z1) + 0.5
end

-- A point on a floor, as it's seen on the screen: in the viewport's pixels, or nil when it's out of view.
function Aim.onScreen(plotIndex: number, floor: number, x: number, z: number): Vector2?
	local at = WorldConfig.cellToWorld(plotIndex, floor, x - 0.5, z - 0.5).Position
	local point, visible = workspace.CurrentCamera:WorldToViewportPoint(at)
	return if visible then Vector2.new(point.X, point.Y) else nil
end

-- The nearest that is inside the floor.
function Aim.clamp(x: number, z: number): (number, number)
	local most = Grid.SIZE - 0.01
	return math.clamp(x, 0, most), math.clamp(z, 0, most)
end

function Aim.isInside(x: number, z: number): boolean
	return x >= 0 and z >= 0 and x < Grid.SIZE and z < Grid.SIZE
end

return Aim
