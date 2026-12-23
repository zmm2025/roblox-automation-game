--!strict
-- The Core Drill grows with each Recore, on every plot, from the Recores attribute on its model: its crown on the Top
-- Level gets bigger, a collar of light spreads around its widest ring, and the glowing parts of its intake, column and
-- crown on every floor take the colour for the number of Recores. It stops growing after Visuals.coreRecore.most of
-- them. The crown stands on the Top Level over the shaft, so however big it gets it covers no cell and no lift.
--
-- The player's own grows when the Recore's sequence shows it (see Finale), or after a while if nothing does.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Colors = require(script.Parent.Parent.factory.Colors)
local Pieces = require(script.Parent.Parent.factory.Pieces)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local WorldEffects = require(script.Parent.WorldEffects)
local FrameProbe = require("../FrameProbe")

local CoreTier = {}

local ART = Visuals.coreRecore
local SPIN_TAG = "WorldSpin"
local PENDING_SECONDS = 20
-- Which of the Core's parts are its crown, and which glow.
local CROWN = { CrownBody = true, CrownGlow = true, CrownSpin = true, CrownTint = true, CrownBob = true }
local GLOWS = { ColumnGlow = true, IntakeGlow = true, CrownGlow = true }
local COLLAR_STUDS = 0.5
local COLLAR_SEEN = 0.3

type Original = { cframe: CFrame, size: Vector3, pivot: CFrame, color: Color3 }

type Plot = {
	index: number,
	model: Instance,
	-- How grown it's drawn, in Recores, which can be part of one while it grows.
	level: number,
	-- How grown it should be.
	target: number,
	collar: Part?,
	-- When it started growing to the target, and how long it takes, while it does.
	from: number,
	startedAt: number?,
	seconds: number,
	pendingAt: number?,
}

local plots: { [number]: Plot } = {}
-- Held strongly, as a weak key can lose an Instance that is still in the world, and let go when the part is.
local originals: { [BasePart]: Original } = {}

local function levelOf(recores: number): number
	return math.clamp(recores, 0, ART.most)
end

local function recoresOf(model: Instance): number
	local recores: any = model:GetAttribute("Recores")
	return if type(recores) == "number" then recores else 0
end

-- How much bigger than modelled the crown is drawn, grown by `level` Recores, which can be part of one, or more than
-- `most` while it overshoots.
local function scaleOf(level: number): number
	local scales = ART.crownScales
	local last = #scales
	local at = math.clamp(level + 1, 1, last)
	local low = math.min(math.floor(at), last - 1)
	local step = scales[low + 1] - scales[low]
	-- Beyond either end, on in the same step.
	return scales[low] + step * (level + 1 - low)
end

-- Where the crown stands, on the Top Level's deck over the plot's Core.
local function crownFoot(plotIndex: number): Vector3
	local x, z = WorldConfig.rectCentre(WorldConfig.CORE)
	return WorldConfig.cellToWorld(plotIndex, 1, x, z).Position + Vector3.yAxis * WorldConfig.FLOOR_HEIGHT
end

local function originalOf(part: BasePart): Original
	local found = originals[part]
	if found == nil then
		found = { cframe = part.CFrame, size = part.Size, pivot = part.PivotOffset, color = part.Color }
		originals[part] = found
		part.Destroying:Once(function()
			originals[part] = nil
		end)
	end
	return found :: Original
end

local function glowColor(level: number): Color3?
	local index = math.ceil(level - 1e-6)
	if index <= 0 then
		return nil
	end
	return Colors.glow(ART.glows[math.min(index, #ART.glows)])
end

local function recolor(part: BasePart, level: number)
	local original = originalOf(part)
	local color = glowColor(level) or original.color
	if CollectionService:HasTag(part, "WorldPulse") then
		WorldEffects.setPulseColor(part, color)
	else
		part.Color = color
	end
end

local function grow(part: BasePart, foot: Vector3, scale: number)
	local original = originalOf(part)
	local spins = CollectionService:HasTag(part, SPIN_TAG)
	if spins then
		-- So that it turns about where it is now.
		part:RemoveTag(SPIN_TAG)
	end
	part.Size = original.size * scale
	part.PivotOffset = original.pivot.Rotation + original.pivot.Position * scale
	part.CFrame = CFrame.new(foot + (original.cframe.Position - foot) * scale) * original.cframe.Rotation
	if spins then
		part:AddTag(SPIN_TAG)
	end
end

local function collarOf(plot: Plot, width: number): Part
	local made = plot.collar
	if made == nil then
		local part = Pieces.block(Vector3.one, Color3.new(1, 1, 1), Enum.Material.Neon)
		part.Name = "CoreCollar"
		part.Shape = Enum.PartType.Cylinder
		part.Transparency = COLLAR_SEEN
		plot.collar = part
		made = part
	end
	assert(made, "the collar")
	made.Size = Vector3.new(COLLAR_STUDS, width, width)
	return made
end

-- Draws a plot's Core grown by `level` Recores, in the colours for `colorLevel` of them.
local function draw(plot: Plot, level: number, colorLevel: number?)
	plot.level = level
	local colors = colorLevel or level
	local foot = crownFoot(plot.index)
	local scale = scaleOf(level)
	-- It grows about the middle of its body, which stands a little out from the foot over the shaft, so that it grows
	-- as far towards the shaft as away from it.
	local body = plot.model:FindFirstChild("CrownBody", true)
	local middle = foot
	if body and body:IsA("BasePart") then
		local at = originalOf(body).cframe.Position
		middle = Vector3.new(at.X, foot.Y, at.Z)
	end
	local width = 0
	for _, part in plot.model:GetDescendants() do
		if part:IsA("BasePart") then
			if CROWN[part.Name] then
				grow(part, middle, scale)
				if part.Name == "CrownBody" then
					width = math.max(originalOf(part).size.X, originalOf(part).size.Z) * scale
				end
			end
			if GLOWS[part.Name] then
				recolor(part, colors)
			end
		end
	end
	local color = glowColor(colors)
	if color and width > 0 then
		local collar = collarOf(plot, width * ART.halo)
		collar.Color = color
		-- Round the crown's widest ring, which hides all but its rim. The crown leans out from its foot, so on the deck
		-- it was a bare disc lying in front of it.
		collar.CFrame = CFrame.new(middle + Vector3.yAxis * ART.haloUp * scale) * CFrame.Angles(0, 0, math.pi / 2)
		collar.Parent = plot.model
	elseif plot.collar then
		plot.collar.Parent = nil
	end
end

-- How fast it grows: past where it's going, then back.
local function overshoot(t: number): number
	local s = 1.6
	local x = t - 1
	return 1 + x * x * ((s + 1) * x + s)
end

local function attributeChanged(plot: Plot)
	local target = levelOf(recoresOf(plot.model))
	if target == plot.target then
		return
	end
	local isOwn = plot.index == SimClient.localPlot()
	plot.target = target
	if isOwn and target > plot.level then
		-- The Recore's sequence shows it.
		plot.pendingAt = os.clock()
		return
	end
	plot.startedAt = nil
	draw(plot, target)
end

-- Grows the player's own Core to what it should be now, over some seconds. Returns where its crown is, or nil when it
-- had nothing to show.
function CoreTier.reveal(plotIndex: number, seconds: number): Vector3?
	local plot = plots[plotIndex]
	if plot == nil or plot.target == plot.level then
		return nil
	end
	plot.pendingAt = nil
	plot.from = plot.level
	plot.startedAt = os.clock()
	plot.seconds = math.max(seconds, 0.1)
	return crownFoot(plotIndex)
end

-- Whether the player's own Core has grown and is waiting to be shown.
function CoreTier.isPending(plotIndex: number): boolean
	local plot = plots[plotIndex]
	return plot ~= nil and plot.pendingAt ~= nil
end

-- Where a plot's crown stands.
function CoreTier.crownAt(plotIndex: number): Vector3
	return crownFoot(plotIndex)
end

local function frame()
	local clock = os.clock()
	for _, plot in plots do
		if plot.startedAt then
			local t = math.clamp((clock - plot.startedAt) / plot.seconds, 0, 1)
			draw(plot, plot.from + (plot.target - plot.from) * overshoot(t), plot.target)
			if t >= 1 then
				plot.startedAt = nil
				draw(plot, plot.target)
			end
		elseif plot.pendingAt and clock - plot.pendingAt > PENDING_SECONDS then
			plot.pendingAt = nil
			draw(plot, plot.target)
		end
	end
end

local function watch(index: number, model: Instance)
	local plot: Plot = {
		index = index,
		model = model,
		level = 0,
		target = 0,
		collar = nil,
		from = 0,
		startedAt = nil,
		seconds = 1,
		pendingAt = nil,
	}
	plots[index] = plot
	model:GetAttributeChangedSignal("Recores"):Connect(function()
		attributeChanged(plot)
	end)
	-- Floors that open are built anew, with their own Core.
	model.DescendantAdded:Connect(function(part)
		if plot.level > 0 and part:IsA("BasePart") and (GLOWS[part.Name] or CROWN[part.Name]) then
			task.defer(draw, plot, plot.level)
		end
	end)
	plot.target = levelOf(recoresOf(model))
	draw(plot, plot.target)
end

function CoreTier.start()
	task.spawn(function()
		local folder = workspace:WaitForChild("World"):WaitForChild("Plots")
		for index = 1, WorldConfig.PLOT_COUNT do
			watch(index, folder:WaitForChild(`Plot{index}`))
		end
	end)
	RunService.Heartbeat:Connect(FrameProbe.wrap("world.CoreTier", frame))
end

-- How grown each plot's Core is drawn, for tests.
function CoreTier.state(): any
	local list = {}
	for index, plot in plots do
		list[tostring(index)] = { level = plot.level, target = plot.target }
	end
	return list
end

return CoreTier
