--!strict
-- Turns the camera to look into the player's mine when a ride puts them on a Lift pad (see PadArrival). Once, at the
-- start of the ride's flash, and never while they are turning it themselves or building. How far out they have zoomed,
-- and how far up or down they look, stay as they were.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ArrivalTurn = require(script.Parent.ArrivalTurn)
local FrameProbe = require("../FrameProbe")
local PadArrival = require(ReplicatedStorage.Shared.PadArrival)
local Store = require("../state/Store")

local PadView = {}

-- Between two frames, less than this is the camera settling and not a player turning it.
local TURN_COSINE = math.cos(math.rad(0.2))

local lastLook = Vector3.zero
local turnedAt = -math.huge

local function watch()
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local look = camera.CFrame.LookVector
	if look:Dot(lastLook) < TURN_COSINE then
		turnedAt = os.clock()
	end
	lastLook = look
end

local function arrive(_floor: number, plotIndex: number?)
	local camera = workspace.CurrentCamera
	-- No plot for a ride to the Top Level.
	if camera == nil or plotIndex == nil then
		return
	end
	local allowed = ArrivalTurn.allowed({
		following = camera.CameraType == Enum.CameraType.Custom and Store.cinematic() == nil,
		building = Store.buildActive(),
		holding = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2),
		quiet = os.clock() - turnedAt,
	})
	if not allowed then
		return
	end
	local facingX, facingZ = PadArrival.facing(plotIndex)
	local look = Vector3.new(ArrivalTurn.look(camera.CFrame.LookVector.Y, facingX, facingZ))
	-- The follow camera goes on from whichever way the camera looks, and puts it behind the player again by itself.
	camera.CFrame = CFrame.lookAlong(camera.CFrame.Position, look)
	lastLook = look
end

function PadView.start(liftRode: RemoteEvent)
	RunService:BindToRenderStep(
		"DeepbeltPadView",
		Enum.RenderPriority.Camera.Value + 1,
		FrameProbe.wrap("camera.PadView", watch)
	)
	liftRode.OnClientEvent:Connect(arrive)
end

return PadView
