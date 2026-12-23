--!strict
-- Flies the local player's character from the pool at the bottom of the shaft up to a spot on their own floor 1.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

local PoolFlight = {}

local SECONDS = 2.6
-- The top of the flight, under floor 1's roof.
local PEAK_Y = WorldConfig.TOP_Y + 26
-- How far through the flight the character reaches the peak, and starts to drift home.
local PEAK_AT = 0.7
local DRIFT_AT = 0.55

-- Where the character should be at `alpha` (0 to 1) of its flight. It goes straight up until it's level with floor 1,
-- so it can't hit the ledges on the way.
local function pathPoint(from: Vector3, to: Vector3, alpha: number): Vector3
	local y
	if alpha < PEAK_AT then
		local rise = alpha / PEAK_AT
		y = from.Y + (PEAK_Y - from.Y) * (1 - (1 - rise) ^ 2)
	else
		local fall = (alpha - PEAK_AT) / (1 - PEAK_AT)
		y = PEAK_Y + (to.Y - PEAK_Y) * fall ^ 2
	end
	local drift = math.clamp((alpha - DRIFT_AT) / (1 - DRIFT_AT), 0, 1)
	drift = drift * drift * (3 - 2 * drift)
	return Vector3.new(from.X + (to.X - from.X) * drift, y, from.Z + (to.Z - from.Z) * drift)
end

local function trail(root: BasePart)
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, 1.5, 0)
	top.Parent = root
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -1.5, 0)
	bottom.Parent = root
	local ribbon = Instance.new("Trail")
	ribbon.Attachment0 = top
	ribbon.Attachment1 = bottom
	ribbon.FaceCamera = true
	ribbon.Color = ColorSequence.new(Color3.fromHex("#a8f6ff"), Color3.fromHex("#18c8ff"))
	ribbon.LightEmission = 1
	ribbon.Transparency = NumberSequence.new(0.2, 1)
	ribbon.Lifetime = 0.6
	ribbon.Parent = root
	local sparks = Instance.new("ParticleEmitter")
	sparks.Color = ColorSequence.new(Color3.fromHex("#a8f6ff"))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(1.6, 0)
	sparks.Lifetime = NumberRange.new(0.5, 1)
	sparks.Speed = NumberRange.new(4, 14)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 80
	sparks.Parent = root

	return function()
		ribbon.Enabled = false
		sparks.Enabled = false
		task.delay(1, function()
			for _, instance in { top, bottom, ribbon, sparks } :: { Instance } do
				instance:Destroy()
			end
		end)
	end
end

local flying: RBXScriptConnection? = nil

local function fly(landing: Vector3)
	local character = Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or flying then
		return
	end
	local from = root.Position
	local to = landing + Vector3.yAxis * 3.5
	local stopTrail = trail(root)
	local started = os.clock()
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)

	local connection
	local function stop()
		connection:Disconnect()
		flying = nil
		stopTrail()
	end
	connection = RunService.Heartbeat:Connect(FrameProbe.wrap("world.PoolFlight", function(dt)
		local alpha = (os.clock() - started) / SECONDS
		if alpha >= 1 or not root:IsDescendantOf(workspace) or humanoid.Health <= 0 then
			if root:IsDescendantOf(workspace) then
				root.AssemblyLinearVelocity = Vector3.zero
			end
			stop()
			return
		end
		-- Steering with velocity rather than moving the part leaves the physics to show other players the flight.
		local step = math.max(dt, 1 / 60)
		local target = pathPoint(from, to, math.min(alpha + step / SECONDS, 1))
		root.AssemblyLinearVelocity = (target - root.Position) / step
	end))
	flying = connection
end

function PoolFlight.start(launched: RemoteEvent)
	launched.OnClientEvent:Connect(fly)
end

return PoolFlight
