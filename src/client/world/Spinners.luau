--!strict
-- Turns everything tagged WorldSpin. A part's SpinSpeed attribute is in radians per second, and it turns about its pivot,
-- along its SpinAxis. The server never moves them, so this is only for show.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Spinners = {}

local TAG = "WorldSpin"
-- Further from the camera than this, they stand still.
local REACH = 420

type Spinner = {
	speed: number,
	axis: Vector3,
	-- How it was built.
	pivot: CFrame,
	offset: CFrame,
}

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

	local parts: { BasePart } = {}
	local cframes: { CFrame } = {}
	RunService.PreRender:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		table.clear(parts)
		table.clear(cframes)
		local eye = camera.CFrame.Position
		local now = os.clock()
		for part, spinner in spinners do
			if (spinner.pivot.Position - eye).Magnitude < REACH then
				local angle = now * spinner.speed % (2 * math.pi)
				table.insert(parts, part)
				table.insert(cframes, spinner.pivot * CFrame.fromAxisAngle(spinner.axis, angle) * spinner.offset)
			end
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end)
end

return Spinners
