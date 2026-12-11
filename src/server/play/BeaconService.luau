--!strict
-- The Star Beacons on the Top Rim: one over the plot of each player who has finished the last layer, for the whole
-- server to see. Each Recore after that raises it a tier: taller, brighter, and a new colour.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PlayerData = require(script.Parent.PlayerData)
local PlotService = require(script.Parent.Parent.world.PlotService)
local ProgressService = require(script.Parent.ProgressService)
local Shapes = require(script.Parent.Parent.world.Shapes)
local SimService = require(script.Parent.Parent.sim.SimService)
local StarBeacon = require(ReplicatedStorage.Shared.content.StarBeacon)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local BeaconService = {}

local NEON = Enum.Material.Neon
local BASE = Color3.fromHex("#2b2140")
-- How far back from the shaft it stands on the Rim, in studs from the plot's north edge.
local BACK = 30
-- The beam of light that goes on up from the top, so it can be seen from the bottom of the shaft.
local BEAM_HEIGHT = 260
-- Clients spin and pulse what has this tag.
local TAG = "StarBeacon"

local folder: Folder? = nil
-- By plot index.
local beacons: { [number]: Model } = {}

local function remove(plotIndex: number)
	local beacon = beacons[plotIndex]
	if beacon then
		beacons[plotIndex] = nil
		beacon:Destroy()
	end
end

-- Builds a plot's beacon at a tier, in place of any it had.
local function show(plotIndex: number, level: number)
	remove(plotIndex)
	local tier = StarBeacon[math.clamp(level, 1, #StarBeacon)]
	if tier == nil or folder == nil then
		return
	end
	local color = Color3.fromHex(tier.color)
	local x, y, z = WorldConfig.plotToWorldXYZ(plotIndex, WorldConfig.FLOOR_SIZE / 2, WorldConfig.RIM_Y, BACK)
	local ground = CFrame.new(x, y, z)
	local height = tier.heightStuds

	local model = Instance.new("Model")
	model.Name = `StarBeacon{plotIndex}`
	model:SetAttribute("PlotIndex", plotIndex)
	model:SetAttribute("Tier", level)
	model:SetAttribute("Color", color)
	Shapes.cylinder(model, ground * CFrame.new(0, 1.5, 0), 16, 3, { name = "Base", color = BASE, solid = true })
	Shapes.cylinder(model, ground * CFrame.new(0, 3.2, 0), 13, 0.6, { name = "Ring", color = color, material = NEON })
	Shapes.cylinder(
		model,
		ground * CFrame.new(0, 3 + height / 2, 0),
		5 + level * 0.5,
		height,
		{ name = "Column", color = color, material = NEON }
	)
	local top = ground * CFrame.new(0, 3 + height + 8, 0)
	local star = Shapes.block(
		model,
		top * CFrame.Angles(math.rad(45), 0, math.rad(45)),
		Vector3.one * (12 + level * 2),
		{ name = "Star", color = Color3.new(1, 1, 1), material = NEON }
	)
	Shapes.block(model, top, Vector3.one * (17 + level * 2), {
		name = "Halo",
		color = color,
		material = NEON,
		transparency = 0.55,
	})
	Shapes.cylinder(model, top * CFrame.new(0, BEAM_HEIGHT / 2, 0), 8 + level, BEAM_HEIGHT, {
		name = "Beam",
		color = color,
		material = NEON,
		transparency = 0.75,
	})
	Shapes.light(star, color, 40 + level * 10, tier.brightness)

	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	sparkles.LightEmission = 1
	sparkles.Size = NumberSequence.new(1.6, 0)
	sparkles.Lifetime = NumberRange.new(1.5, 3)
	sparkles.Speed = NumberRange.new(8, 20)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Rate = 12 + level * 4
	sparkles.Parent = star

	model:AddTag(TAG)
	model.Parent = folder
	beacons[plotIndex] = model
end

local function refresh(player: Player)
	local data, plotIndex = PlayerData.get(player), PlotService.getPlot(player)
	if data and plotIndex and data.progress.beacon > 0 then
		show(plotIndex, data.progress.beacon)
	end
end

function BeaconService.init()
	PlayerData.loaded:Connect(refresh)
	SimService.plotAdded:Connect(function(_, player)
		refresh(player)
	end)
	ProgressService.beaconChanged:Connect(function(player, level)
		local plotIndex = PlotService.getPlot(player)
		if plotIndex then
			show(plotIndex, level)
		end
	end)
	PlotService.ownerChanged:Connect(function(plotIndex, owner)
		if owner == nil then
			remove(plotIndex)
		end
	end)
end

function BeaconService.start()
	local made = Instance.new("Folder")
	made.Name = "StarBeacons"
	made.Parent = Workspace
	folder = made
end

return BeaconService
