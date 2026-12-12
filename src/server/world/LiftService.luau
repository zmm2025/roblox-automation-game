--!strict
-- The player lift: stand on a pad for a moment and arrive on the same pad one open floor down, or back on floor 1 from
-- the deepest. The server works out who is standing where; clients only hear about a ride to play its effect. A player
-- can also ask to ride straight to any open floor of their own plot, or up to the Top Rim, from the HUD.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PlotService = require(script.Parent.PlotService)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local LiftService = {}

local CHECK_SECONDS = 0.1
local BOARD_SECONDS = 0.45
-- Between two rides asked for from the HUD.
local TRAVEL_SECONDS = 1
-- On the Rim: how far from the event stage's middle to land, along the deck, and how high to drop in from.
local STAGE_SIDE = 18
local DROP = 4
-- Over the player's own plot on the Rim, in cells from its back wall.
local RIM_CELL_Z = 15.5
-- How high above the pad a root part can be: standing height plus a hop.
local REACH = 9

type Rider = {
	-- When they stepped on, or nil when they're off the pad.
	since: number?,
	-- Set by a ride until they step off, so they don't keep going.
	rode: boolean,
}

local riders: { [Player]: Rider } = {}
local travelledAt: { [Player]: number } = {}

-- The plot and floor of the pad that a position is on.
local function padAt(position: Vector3): (number?, number?)
	local plotIndex, floor, x, z = WorldConfig.locate(position)
	if
		plotIndex
		and floor
		and x
		and z
		and WorldConfig.inRect(WorldConfig.LIFT_PAD, x, z)
		and position.Y - WorldConfig.floorY(floor) <= REACH
	then
		return plotIndex, floor
	end
	return nil, nil
end

local function check(player: Player, rode: RemoteEvent)
	local rider = riders[player]
	if not rider then
		rider = { rode = false }
		riders[player] = rider
	end

	local character = player.Character
	local root = character and character.PrimaryPart
	local plotIndex, floor
	if root then
		plotIndex, floor = padAt(root.Position)
	end
	if not (character and root and plotIndex and floor) then
		rider.since = nil
		rider.rode = false
		return
	end

	local now = os.clock()
	local since = rider.since or now
	rider.since = since
	local unlocked = PlotService.getUnlocked(plotIndex)
	if rider.rode or unlocked < 2 or now - since < BOARD_SECONDS then
		return
	end

	rider.rode = true
	local target = if floor < unlocked then floor + 1 else 1
	-- Straight up or down, so they keep their place on the pad.
	local rise = WorldConfig.floorY(target) - WorldConfig.floorY(floor)
	character:PivotTo(character:GetPivot() + Vector3.yAxis * rise)
	rode:FireClient(player, target)
end

-- Where a ride to the Rim lands: beside the event stage, or over the player's own plot.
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

-- Rides a player to a floor of their own plot, or to the Rim with floor 0. Anything else is ignored.
local function travel(player: Player, rode: RemoteEvent, floor: any, toStage: any)
	if type(floor) ~= "number" or floor ~= floor // 1 or type(toStage) ~= "boolean" then
		return
	end
	local plotIndex = PlotService.getPlot(player)
	local character = player.Character
	if plotIndex == nil or character == nil then
		return
	end
	if floor < 0 or floor > PlotService.getUnlocked(plotIndex) then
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
	-- On the pad, as if they had ridden it, and kept from riding on until they step off.
	local x, z = WorldConfig.rectCentre(WorldConfig.LIFT_PAD)
	local pad = WorldConfig.cellToWorld(plotIndex, floor, x, z)
	local at = pad.Position + Vector3.yAxis * DROP
	character:PivotTo(CFrame.lookAt(at, Vector3.new(0, at.Y, 0)))
	riders[player] = { since = now, rode = true }
	rode:FireClient(player, floor)
end

-- `rode` fires to a rider with the floor they arrive on. `travelTo` is how a player asks to ride somewhere.
function LiftService.start(rode: RemoteEvent, travelTo: RemoteEvent)
	travelTo.OnServerEvent:Connect(function(player, floor, toStage)
		travel(player, rode, floor, toStage)
	end)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < CHECK_SECONDS then
			return
		end
		elapsed = 0
		for _, player in Players:GetPlayers() do
			check(player, rode)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		riders[player] = nil
		travelledAt[player] = nil
	end)
end

return LiftService
