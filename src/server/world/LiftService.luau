--!strict
-- Getting about. A player asks to ride straight to any open floor of their own plot, up to the Top Level, or home: from
-- the buttons over each floor's lift pad, the HUD, or the pad on the Top Level. Home is the floor of their own plot
-- they last stood on. Standing on the pad on the Top Level for a moment also rides home. The server works out who is
-- standing where; clients only hear about a ride to play its effect. Anyone found standing on a layer they haven't
-- opened, after a fall down the shaft, rides back up to their deepest open floor.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FrameProbe = require(script.Parent.Parent.sim.FrameProbe)
local PadArrival = require(ReplicatedStorage.Shared.PadArrival)
local PlotService = require(script.Parent.PlotService)
local Sealed = require(ReplicatedStorage.Shared.rules.Sealed)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local LiftService = {}

-- Asks for a ride home, in place of a floor.
LiftService.HOME = -1

local CHECK_SECONDS = 0.1
local BOARD_SECONDS = 0.45
-- Between two rides asked for from the HUD.
local TRAVEL_SECONDS = 1
-- On the Top Level: how far from the event stage's middle to land, along the deck, and how high to drop in from.
local STAGE_SIDE = 18
local DROP = 4
-- Over the player's own plot on the Top Level, in cells from its back wall.
local RIM_CELL_Z = 15.5
-- How high above the pad a root part can be: standing height plus a hop.
local REACH = 9
-- The pad on the Top Level, as WorldBuilder makes it.
local RIM_PAD = "RimSpawn"

-- Someone on the pad on the Top Level.
type Rider = {
	-- When they stepped on.
	since: number?,
	-- Set by a ride until they step off, so they don't keep going.
	rode: boolean,
}

local riders: { [Player]: Rider } = {}
local travelledAt: { [Player]: number } = {}
-- The floor of their own plot that each player last stood on.
local homes: { [Player]: number } = {}
local rimPad: BasePart? = nil
-- How many checks in a row each player has been found on a layer they haven't opened. See Sealed.
local offChecks: { [Player]: number } = {}

-- Whether a position is on the pad on the Top Level.
local function onRimPad(position: Vector3): boolean
	if rimPad == nil then
		local found = workspace:FindFirstChild(RIM_PAD, true)
		rimPad = if found and found:IsA("BasePart") then found else nil
	end
	local pad = rimPad
	if pad == nil then
		return false
	end
	local offset = pad.CFrame:PointToObjectSpace(position)
	local rise = position.Y - pad.Position.Y
	return math.sqrt(offset.X ^ 2 + offset.Z ^ 2) <= pad.Size.X / 2 and rise >= 0 and rise <= REACH
end

local toPad: (player: Player, character: Model, rode: RemoteEvent, plotIndex: number, floor: number) -> ()

-- Notes the floor a player stands on in their own plot, and rides them home once they have stood on the Top Level's pad
-- for a moment.
local function check(player: Player, rode: RemoteEvent)
	local character = player.Character
	local root = character and character.PrimaryPart
	local plotIndex = PlotService.getPlot(player)
	if character == nil or root == nil or plotIndex == nil then
		riders[player] = nil
		return
	end
	local at, floor = WorldConfig.locate(root.Position)
	if at == plotIndex and floor and floor <= PlotService.getUnlocked(plotIndex) then
		homes[player] = floor
	end

	local rider = riders[player]
	if not onRimPad(root.Position) then
		riders[player] = nil
		return
	elseif rider == nil then
		riders[player] = { since = os.clock(), rode = false }
		return
	elseif rider.rode or os.clock() - (rider.since or 0) < BOARD_SECONDS then
		return
	end
	local home = math.clamp(homes[player] or 1, 1, math.max(PlotService.getUnlocked(plotIndex), 1))
	rider.rode = true
	toPad(player, character, rode, plotIndex, home)
end

-- Where a ride to the Top Level lands: beside the event stage, or over the player's own plot.
local function rimFrame(plotIndex: number, toStage: boolean): CFrame
	if toStage then
		local x, y, z = WorldConfig.stageXYZ()
		local stage = Vector3.new(x, y, z)
		-- Across the deck from the stage's middle.
		local along = Vector3.new(-z, 0, x).Unit
		local at = stage + along * STAGE_SIDE + Vector3.yAxis * DROP
		return CFrame.lookAt(at, Vector3.new(stage.X, at.Y, stage.Z))
	end
	local x, _, z = WorldConfig.plotToWorldXYZ(plotIndex, WorldConfig.FLOOR_SIZE / 2, 0, RIM_CELL_Z * WorldConfig.CELL)
	local at = Vector3.new(x, WorldConfig.RIM_Y + DROP, z)
	return CFrame.lookAt(at, Vector3.new(0, at.Y, 0))
end

-- Puts a player on the lift pad of one of their floors, as if they had ridden it, looking into their mine. The client
-- turns their camera the same way.
function toPad(player: Player, character: Model, rode: RemoteEvent, plotIndex: number, floor: number)
	local x, y, z = PadArrival.spot(plotIndex, floor)
	local facingX, facingZ = PadArrival.facing(plotIndex)
	character:PivotTo(CFrame.lookAlong(Vector3.new(x, y + DROP, z), Vector3.new(facingX, 0, facingZ)))
	homes[player] = floor
	rode:FireClient(player, floor, plotIndex)
end

-- Rides a player to a floor of their own plot, to the Top Level with floor 0, or home with LiftService.HOME. Anything
-- else is ignored.
local function travel(player: Player, rode: RemoteEvent, floor: any, toStage: any)
	if type(floor) ~= "number" or floor ~= floor // 1 or type(toStage) ~= "boolean" then
		return
	end
	local plotIndex = PlotService.getPlot(player)
	local character = player.Character
	if plotIndex == nil or character == nil then
		return
	end
	local unlocked = PlotService.getUnlocked(plotIndex)
	if floor == LiftService.HOME then
		floor = math.clamp(homes[player] or 1, 1, math.max(unlocked, 1))
	end
	if floor < 0 or floor > unlocked then
		return
	end
	local now = os.clock()
	if now - (travelledAt[player] or -math.huge) < TRAVEL_SECONDS then
		return
	end
	travelledAt[player] = now
	if floor == 0 then
		character:PivotTo(rimFrame(plotIndex, toStage))
		rode:FireClient(player, 1)
		return
	end
	toPad(player, character, rode, plotIndex, floor)
end

-- Puts someone standing on a layer they haven't opened back on their deepest open floor, and tells them why.
local function keepOut(player: Player, rode: RemoteEvent, keptOut: RemoteEvent)
	local plotIndex = PlotService.getPlot(player)
	local character = player.Character
	local root = character and character.PrimaryPart
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if plotIndex == nil or character == nil or root == nil or humanoid == nil or humanoid.Health <= 0 then
		offChecks[player] = nil
		return
	end
	local unlocked = math.max(PlotService.getUnlocked(plotIndex), 1)
	local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
	local off = Sealed.isOff(WorldConfig.floorOfY(root.Position.Y), unlocked, grounded)
	local count, move = Sealed.watch(offChecks[player] or 0, off)
	offChecks[player] = count
	if move then
		toPad(player, character, rode, plotIndex, unlocked)
		keptOut:FireClient(player, unlocked)
	end
end

-- `rode` fires to a rider with the floor they arrive on, and the plot when they arrive on one of its lift pads. `travelTo` is how a player asks to ride somewhere. `keptOut`
-- fires to someone put back on their deepest open floor, with that floor.
function LiftService.start(rode: RemoteEvent, travelTo: RemoteEvent, keptOut: RemoteEvent)
	travelTo.OnServerEvent:Connect(function(player, floor, toStage)
		travel(player, rode, floor, toStage)
	end)
	local elapsed, sinceGuard = 0, 0
	RunService.Heartbeat:Connect(FrameProbe.wrap("lifts", function(dt)
		elapsed += dt
		sinceGuard += dt
		if elapsed < CHECK_SECONDS then
			return
		end
		elapsed = 0
		local isGuarding = sinceGuard >= Sealed.CHECK_SECONDS
		if isGuarding then
			sinceGuard = 0
		end
		for _, player in Players:GetPlayers() do
			check(player, rode)
			if isGuarding then
				keepOut(player, rode, keptOut)
			end
		end
	end))
	Players.PlayerRemoving:Connect(function(player)
		riders[player] = nil
		travelledAt[player] = nil
		offChecks[player] = nil
		homes[player] = nil
	end)
end

return LiftService
