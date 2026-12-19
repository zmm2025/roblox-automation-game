--!strict
-- Draws the build grid on whichever floor the local player is on, in build mode only (see GridShow). One set of lines,
-- moved from floor to floor.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Comfort = require("../state/Comfort")
local GridShow = require(script.Parent.GridShow)
local LayerPalettes = require(ReplicatedStorage.Shared.LayerPalettes)
local Store = require("../state/Store")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local FloorGrid = {}

local LINE_WIDTH = 0.14
-- Every this many cells, a thicker line.
local MAJOR = 4
-- Over the build floor's pattern (see Scenery.ground and FloorSurface), which is no more than 0.07 up.
local LIFT = 0.1
-- How far the build floor's pattern fades towards nothing while the grid shows, so the grid, the ghost and the marks
-- read over it.
local PATTERN_FADE = 0.75

type Line = { part: Part, offset: CFrame, major: boolean }

local function buildLines(parent: Instance): { Line }
	local lines = {}
	local size = WorldConfig.FLOOR_SIZE
	for i = 1, WorldConfig.GRID - 1 do
		local major = i % MAJOR == 0
		local along = i * WorldConfig.CELL
		local width = if major then LINE_WIDTH * 2 else LINE_WIDTH
		for _, turned in { false, true } do
			local part = Instance.new("Part")
			part.Name = "GridLine"
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Material = Enum.Material.SmoothPlastic
			part.Size = Vector3.new(width, 0.05, size)
			part.Parent = parent
			table.insert(lines, {
				part = part,
				offset = if turned
					then CFrame.new(size / 2, LIFT - 0.02, along) * CFrame.Angles(0, math.pi / 2, 0)
					else CFrame.new(along, LIFT, size / 2),
				major = major,
			})
		end
	end
	return lines
end

function FloorGrid.start()
	local folder = Instance.new("Folder")
	folder.Name = "FloorGrid"
	local lines = buildLines(folder)

	local shownPlot: number?, shownFloor: number?
	local level = 0
	-- The parts of the shown floor's pattern.
	local patterns: { BasePart } = {}
	local function shade(part: BasePart, at: number)
		local shown = part:GetAttribute("Shown") :: number? or 0
		local fade = part:GetAttribute("Fade") :: number? or PATTERN_FADE
		part.Transparency = shown + (1 - shown) * fade * at
	end
	local function show(plotIndex: number, floor: number)
		if plotIndex == shownPlot and floor == shownFloor then
			return
		end
		shownPlot, shownFloor = plotIndex, floor
		for _, part in patterns do
			shade(part, 0)
		end
		table.clear(patterns)
		for _, part in CollectionService:GetTagged("BuildFloorPattern") do
			if
				part:IsA("BasePart")
				and part:GetAttribute("Plot") == plotIndex
				and part:GetAttribute("Floor") == floor
			then
				table.insert(patterns, part)
				shade(part, level)
			end
		end
		local origin = WorldConfig.floorOrigin(plotIndex, floor)
		local palette = LayerPalettes[floor]
		local base = Color3.fromHex(palette.floor)
		local minor = base:Lerp(Color3.new(1, 1, 1), 0.25)
		local major = base:Lerp(Color3.fromHex(palette.accent), 0.6)
		for _, line in lines do
			line.part.CFrame = origin * line.offset
			line.part.Color = if line.major then major else minor
		end
	end

	-- The client draws some of a floor's pattern itself, see FloorSurface, and does it after arriving on its layer.
	CollectionService:GetInstanceAddedSignal("BuildFloorPattern"):Connect(function(instance: Instance)
		if not instance:IsA("BasePart") then
			return
		end
		local part = instance :: BasePart
		if part:GetAttribute("Plot") == shownPlot and part:GetAttribute("Floor") == shownFloor then
			table.insert(patterns, part)
			shade(part, level)
		end
	end)

	local function fade(to: number)
		level = to
		for _, line in lines do
			line.part.Transparency = 1 - level
		end
		for _, part in patterns do
			shade(part, level)
		end
		folder.Parent = if level > 0 then workspace else nil
	end
	fade(0)

	RunService.Heartbeat:Connect(function(dt)
		local character = Players.LocalPlayer.Character
		local root = character and character.PrimaryPart
		if root then
			local plotIndex, floor = WorldConfig.locate(root.Position)
			if plotIndex and floor then
				show(plotIndex, floor)
			end
		end
		local wanted = GridShow.wanted(Store.buildActive(), Store.cinematic() ~= nil) and shownPlot ~= nil
		local next = GridShow.step(level, wanted, dt, Comfort.still())
		if next ~= level then
			fade(next)
		end
	end)
end

return FloorGrid
