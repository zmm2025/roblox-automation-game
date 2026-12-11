--!strict
-- The player lift: stand on a pad for a moment and arrive on the same pad one open floor down, or back on floor 1 from
-- the deepest. The server works out who is standing where; clients only hear about a ride to play its effect.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PlotService = require(script.Parent.PlotService)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local LiftService = {}

local CHECK_SECONDS = 0.1
local BOARD_SECONDS = 0.45
-- How high above the pad a root part can be: standing height plus a hop.
local REACH = 9

type Rider = {
	-- When they stepped on, or nil when they're off the pad.
	since: number?,
	-- Set by a ride until they step off, so they don't keep going.
	rode: boolean,
}

local riders: { [Player]: Rider } = {}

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

-- `rode` fires to a rider with the floor they arrive on.
function LiftService.start(rode: RemoteEvent)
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
	end)
end

return LiftService
