--!strict
-- When a change joins a drill up to the Core for the first time: a pulse of light runs down the line, and "Connected!"
-- pops up where it sells.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Cues = require("../play/Cues")
local Effects = require(script.Parent.Parent.factory.Effects)
local Pieces = require(script.Parent.Parent.factory.Pieces)
local Popups = require(script.Parent.Popups)
local Preview = require(script.Parent.Preview)
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Trace = require(script.Parent.Parent.guide.Trace)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

local Joined = {}

local COLOR = Color3.fromHex("#5bffb0")
-- How long the pulse takes over each building on the way, and the most it takes in all.
local CELL_SECONDS = 0.07
local MOST_SECONDS = 1.4
local HEIGHT = 1.2
local SIZE = Vector3.new(1.6, 1.6, 1.6)

-- Runs a pulse along the middles of a line, then says it's connected where it ends.
local function pulse(plotIndex: number, points: { { x: number, z: number, floor: number } })
	local spots: { Vector3 } = {}
	for _, point in points do
		local at = WorldConfig.cellToWorld(plotIndex, point.floor, point.x, point.z)
		table.insert(spots, at.Position + Vector3.yAxis * HEIGHT)
	end
	if #spots < 2 then
		return
	end
	local ball = Pieces.block(SIZE, COLOR, Enum.Material.Neon)
	ball.Name = "Connected"
	ball.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Color = COLOR
	light.Range = 12
	light.Brightness = 3
	light.Parent = ball
	ball.CFrame = CFrame.new(spots[1])
	ball.Parent = workspace
	local seconds = math.min(CELL_SECONDS * #spots, MOST_SECONDS)
	local began = os.clock()
	local passed = 1
	local connection: RBXScriptConnection? = nil
	connection = RunService.PreRender:Connect(FrameProbe.wrap("build.Joined", function()
		local through = math.clamp((os.clock() - began) / seconds, 0, 1) * (#spots - 1)
		local i = math.min(math.floor(through) + 1, #spots - 1)
		local at = spots[i]:Lerp(spots[i + 1], through - (i - 1))
		ball.CFrame = CFrame.new(at)
		if i > passed then
			passed = i
			Effects.burst(spots[i], COLOR, 4)
		end
		if through >= #spots - 1 then
			(connection :: RBXScriptConnection):Disconnect()
			ball:Destroy()
			local last = spots[#spots]
			Effects.burst(last, COLOR, 24, true)
			Effects.ring(last - Vector3.yAxis * HEIGHT, COLOR, 8)
			Popups.show(Strings.build.connected, last + Vector3.yAxis * 3, COLOR, true)
			Cues.play("Discovery", last)
		end
	end))
end

-- Plays the pulse for the first drill on `floor` that `commands` join up to the Core, if any do.
function Joined.check(before: Preview.Preview?, after: Preview.Preview?, floor: number)
	if before == nil or after == nil then
		return
	end
	local joined = Trace.joined(before, after, floor)
	local first = joined[1]
	if first then
		pulse(after.plotIndex, Trace.cells(first.from, first.path))
	end
end

return Joined
