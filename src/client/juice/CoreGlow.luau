--!strict
-- The Core lights up as it takes things in: a column of light that warms up the faster they come, with coins leaping out
-- of it. It follows the flow of sales smoothly and never flashes with each one. While the next layer waits for the player
-- to break through, the Core on their deepest floor breathes slowly, as if waiting to be told to dig on.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Comfort = require("../state/Comfort")
local Content = require(ReplicatedStorage.Shared.content.Content)
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local Pieces = require(script.Parent.Parent.factory.Pieces)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Theme = require("../ui/Theme")
local Warmth = require(script.Parent.Parent.factory.Warmth)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

local CoreGlow = {}

-- How see-through the column is when it's as warm as it gets, and how bright its light.
local MOST_SHOWN = 0.16
local MOST_LIGHT = 1.4
local COLUMN_STUDS = 30
local COLUMN_WIDTH = 9
local MOST_COINS = 30 -- a second
-- While a breakthrough waits: how bright the column is at the bottom and top of its breath, and how long a breath takes.
local WAIT_LOW = 0.3
local WAIT_HIGH = 0.65
local WAIT_SECONDS = 2.4
-- A sale that is further than this from the Core's intake went somewhere else.
local NEAR_STUDS = 12

local warmth = Warmth.new()
-- Coins that may still be thrown.
local allowance = MOST_COINS
local isLit = false

local column: Part
local light: PointLight
local coins: ParticleEmitter
local isBuilt = false

local function build()
	local part =
		Pieces.block(Vector3.new(COLUMN_STUDS, COLUMN_WIDTH, COLUMN_WIDTH), Theme.colors.gold, Enum.Material.Neon)
	part.Name = "CoreGlow"
	part.Shape = Enum.PartType.Cylinder
	part.Transparency = 1
	column = part

	local attachment = Instance.new("Attachment")
	-- The cylinder is on its side, so its left is down.
	attachment.Position = Vector3.new(-COLUMN_STUDS / 2 + 3, 0, 0)
	attachment.Parent = part
	local lamp = Instance.new("PointLight")
	lamp.Color = Theme.colors.gold
	lamp.Range = 34
	lamp.Brightness = 0
	lamp.Shadows = false
	lamp.Parent = attachment
	light = lamp

	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Color = ColorSequence.new(Color3.fromHex("#fff6b0"), Theme.colors.gold)
	emitter.LightEmission = 0.8
	emitter.LightInfluence = 0
	emitter.Lifetime = NumberRange.new(0.6, 1)
	emitter.Speed = NumberRange.new(22, 34)
	emitter.EmissionDirection = Enum.NormalId.Right
	emitter.SpreadAngle = Vector2.new(28, 28)
	emitter.Acceleration = Vector3.new(0, -60, 0)
	emitter.RotSpeed = NumberRange.new(-400, 400)
	emitter.Size = NumberSequence.new(1.1, 0.5)
	emitter.Parent = attachment
	coins = emitter
	isBuilt = true
end

local function place(plotIndex: number, floor: number)
	local core = Content.core
	local middle =
		WorldConfig.cellToWorld(plotIndex, floor, core.x + (core.width - 1) / 2, core.z + (core.depth - 1) / 2)
	local frame = middle * CFrame.new(0, COLUMN_STUDS / 2, 0) * CFrame.Angles(0, 0, math.pi / 2)
	column.CFrame = frame
	isLit = true
	column.Parent = workspace
end

-- A sale to the Core: `size` is how much to make of it, and 1 is an ordinary item.
function CoreGlow.kick(position: Vector3, size: number)
	local plotIndex = SimClient.localPlot()
	local onPlot, floor = WorldConfig.locate(position)
	if plotIndex == nil or onPlot ~= plotIndex or floor == nil then
		return
	end
	local mouth = FactoryView.coreMouth(plotIndex, floor)
	if mouth == nil or (mouth - position).Magnitude > NEAR_STUDS then
		return
	end
	place(plotIndex, floor)
	Warmth.kick(warmth, size)
	local count = math.min(math.ceil(2 * size), allowance // 1)
	if count > 0 then
		allowance -= count
		coins:Emit(count)
	end
end

-- The Core surging, for the finale: as bright as it gets, with a fountain of coins, on one of the player's floors.
function CoreGlow.surge(plotIndex: number, floor: number)
	if not isBuilt then
		return
	end
	place(plotIndex, floor)
	warmth.heat, warmth.level = 1, 1
	coins:Emit(16)
end

-- The deepest floor of the player's, while the layer under it waits for them to break through.
local function waitingFloor(): number?
	local order = Store.order()
	return if order and order.ready and order.nextLayer then order.nextLayer - 1 else nil
end

local function frame(dt: number)
	allowance = math.min(allowance + MOST_COINS * dt, MOST_COINS)
	local waiting = waitingFloor()
	local plotIndex = SimClient.localPlot()
	if waiting and plotIndex and isBuilt then
		if not isLit then
			place(plotIndex, waiting)
		end
	end
	if not isLit then
		return
	end
	local level = Warmth.step(warmth, dt)
	if waiting then
		local breath = Warmth.breath(os.clock(), WAIT_SECONDS, Comfort.still())
		level = math.max(level, WAIT_LOW + (WAIT_HIGH - WAIT_LOW) * breath)
	end
	if level <= 0 then
		isLit = false
		column.Transparency = 1
		light.Brightness = 0
		return
	end
	column.Transparency = 1 - MOST_SHOWN * level
	light.Brightness = MOST_LIGHT * level
	if not Comfort.still() then
		local width = COLUMN_WIDTH * (0.85 + 0.25 * level)
		column.Size = Vector3.new(COLUMN_STUDS, width, width)
	end
end

function CoreGlow.start()
	build()
	FactoryView.sold:Connect(function(plotIndex: number, _item: any, variant: string, _value: number, position: Vector3)
		if plotIndex == SimClient.localPlot() then
			CoreGlow.kick(position, if variant == "none" then 1 else 4)
		end
	end)
	RunService.PreRender:Connect(FrameProbe.wrap("juice.CoreGlow", frame))
end

return CoreGlow
