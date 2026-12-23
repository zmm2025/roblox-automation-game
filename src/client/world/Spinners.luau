--!strict
-- Turns everything tagged WorldSpin, and floats everything tagged WorldBob up and down. A part's SpinSpeed attribute is in
-- radians per second, and it turns about its pivot, along its SpinAxis. A bobbing part slides along its BobAxis, between
-- BobMin and BobMax studs from where it was built. Nobody else moves them, so this is only for show.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Eye = require("../factory/Eye")
local InView = require("./InView")
local FrameProbe = require("../FrameProbe")

local Spinners = {}

local TAG = "WorldSpin"
local BOB_TAG = "WorldBob"
-- Up and down this often, in radians per second.
local BOB_SPEED = 1.3
-- Further from the camera than this, they stand still.
local REACH = 420

type Bobber = {
	rest: CFrame,
	axis: Vector3,
	low: number,
	high: number,
	-- So that they don't all go up and down together.
	phase: number,
	-- How far from its rest it can reach.
	radius: number,
}

type Spinner = {
	speed: number,
	axis: Vector3,
	-- How it was built.
	pivot: CFrame,
	offset: CFrame,
	-- How far from its pivot it can reach.
	radius: number,
}

local function couldSee(at: Vector3, radius: number, eye: Vector3, look: Vector3): boolean
	local from = at - eye
	return InView.could(from:Dot(look), from.Magnitude, radius, Eye.cone)
end

function Spinners.start()
	local spinners: { [BasePart]: Spinner } = {}
	local function add(instance: Instance)
		if instance:IsA("BasePart") then
			local speed: any = instance:GetAttribute("SpinSpeed")
			local axis: any = instance:GetAttribute("SpinAxis")
			local pivot = instance:GetPivot()
			spinners[instance] = {
				speed = if type(speed) == "number" then speed else 1,
				axis = if typeof(axis) == "Vector3" then axis else Vector3.yAxis,
				pivot = pivot,
				offset = pivot:ToObjectSpace(instance.CFrame),
				radius = (instance.Position - pivot.Position).Magnitude + instance.Size.Magnitude / 2,
			}
		end
	end
	for _, instance in CollectionService:GetTagged(TAG) do
		add(instance)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance)
		spinners[instance :: BasePart] = nil
	end)

	local bobbers: { [BasePart]: Bobber } = {}
	local function addBobber(instance: Instance)
		if instance:IsA("BasePart") then
			local axis: any = instance:GetAttribute("BobAxis")
			local low: any = instance:GetAttribute("BobMin")
			local high: any = instance:GetAttribute("BobMax")
			local rest = instance.CFrame
			bobbers[instance] = {
				rest = rest,
				axis = if typeof(axis) == "Vector3" then axis else Vector3.yAxis,
				low = if type(low) == "number" then low else 0,
				high = if type(high) == "number" then high else 0,
				phase = (rest.X + rest.Z) * 0.1,
				radius = instance.Size.Magnitude / 2 + math.max(
					math.abs(if type(low) == "number" then low else 0),
					math.abs(if type(high) == "number" then high else 0)
				),
			}
		end
	end
	for _, instance in CollectionService:GetTagged(BOB_TAG) do
		addBobber(instance)
	end
	CollectionService:GetInstanceAddedSignal(BOB_TAG):Connect(addBobber)
	CollectionService:GetInstanceRemovedSignal(BOB_TAG):Connect(function(instance)
		bobbers[instance :: BasePart] = nil
	end)

	local parts: { BasePart } = {}
	local cframes: { CFrame } = {}
	RunService.PreRender:Connect(FrameProbe.wrap("world.Spinners", function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		table.clear(parts)
		table.clear(cframes)
		local eye = camera.CFrame.Position
		local look = camera.CFrame.LookVector
		local now = os.clock()
		-- One off the screen stays where it is until it could be on it. Where it should be depends only on the time, so
		-- it is right again from the first frame it could be seen.
		for part, spinner in spinners do
			local at = spinner.pivot.Position
			if (at - eye).Magnitude < REACH and couldSee(at, spinner.radius, eye, look) then
				local angle = now * spinner.speed % (2 * math.pi)
				table.insert(parts, part)
				table.insert(cframes, spinner.pivot * CFrame.fromAxisAngle(spinner.axis, angle) * spinner.offset)
			end
		end
		for part, bobber in bobbers do
			local at = bobber.rest.Position
			if (at - eye).Magnitude < REACH and couldSee(at, bobber.radius, eye, look) then
				local through = 0.5 + 0.5 * math.sin(now * BOB_SPEED + bobber.phase)
				table.insert(parts, part)
				table.insert(
					cframes,
					bobber.rest * CFrame.new(bobber.axis * (bobber.low + (bobber.high - bobber.low) * through))
				)
			end
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end))
end

return Spinners
