--!strict
-- The event stage on the Top Level, where the Giant Geode stands. Its band takes the colour of the server event that's
-- running. The model can't be stood on, so a flat round floor at the height of its deck goes with it. It's put away
-- while the camera is below layer 1, where it can't be seen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Colors = require(script.Parent.Parent.factory.Colors)
local Pieces = require(script.Parent.Parent.factory.Pieces)
local Store = require("../state/Store")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

local EventStage = {}

local ART = Visuals.eventStage
local CHECK_SECONDS = 0.5
-- The walking surface, across. A little inside the deck's edge.
local FLOOR_STUDS = 29

local band: { BasePart } = {}
local shown: string? = "none"
local folder: Folder? = nil

-- Where the stage stands, facing the middle of the shaft.
function EventStage.frame(): CFrame
	local x, y, z = WorldConfig.stageXYZ()
	return CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(0, y, 0))
end

-- The top of its deck, where things stand on it.
function EventStage.deck(): CFrame
	return EventStage.frame() * CFrame.new(0, ART.deckStuds, 0)
end

local function colorOf(event: string?): Color3
	local hex = if event then (Visuals.events :: any)[event] else nil
	return Colors.of(hex or Visuals.events.stageIdle)
end

local function build(): Folder
	local made = Instance.new("Folder")
	made.Name = "EventStage"
	local at = EventStage.frame()
	for _, piece in Pieces.of(ART.model) do
		local part = piece.part:Clone()
		part.CFrame = at * piece.offset
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Parent = made
		if piece.role == "Tint" then
			table.insert(band, part)
		end
	end
	local floor = Instance.new("Part")
	floor.Name = "StageFloor"
	floor.Shape = Enum.PartType.Cylinder
	floor.Anchored = true
	floor.CanCollide = true
	floor.CanQuery = true
	floor.CanTouch = false
	floor.CastShadow = false
	floor.Transparency = 1
	floor.Size = Vector3.new(ART.deckStuds, FLOOR_STUDS, FLOOR_STUDS)
	floor.CFrame = CFrame.new(at.Position + Vector3.yAxis * ART.deckStuds / 2) * CFrame.Angles(0, 0, math.pi / 2)
	floor.Parent = made
	made.Parent = workspace
	return made
end

local function update()
	local camera = workspace.CurrentCamera
	local stage = folder
	if camera and stage then
		local seen = WorldConfig.layerOfY(camera.CFrame.Y) == 1
		stage.Parent = if seen then workspace else nil
	end
	local event = Store.event()
	local kind = if event then event.kind else nil
	if kind == shown then
		return
	end
	shown = kind
	local color = colorOf(kind)
	for _, part in band do
		part.Color = color
	end
end

function EventStage.start()
	folder = build()
	local elapsed = CHECK_SECONDS
	RunService.Heartbeat:Connect(FrameProbe.wrap("world.EventStage", function(dt)
		elapsed += dt
		if elapsed >= CHECK_SECONDS then
			elapsed = 0
			update()
		end
	end))
end

return EventStage
