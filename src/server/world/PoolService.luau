--!strict
-- The pool at the bottom of the shaft throws people back up to their own floor 1. Each client flies its own character,
-- which keeps it smooth. If one doesn't get there, the server puts it there.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FrameProbe = require(script.Parent.Parent.sim.FrameProbe)
local PlotService = require(script.Parent.PlotService)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local PoolService = {}

-- A root part below this has reached the pool.
local POOL_Y = WorldConfig.POOL_Y + 9
-- How long a client has to get its character out of the pool.
local LAUNCH_SECONDS = 2

local launchedAt: { [Player]: number } = {}

local function check(player: Player, launched: RemoteEvent)
	local root = player.Character and player.Character.PrimaryPart
	local plotIndex = PlotService.getPlot(player)
	if not root or not plotIndex or root.Position.Y > POOL_Y then
		launchedAt[player] = nil
		return
	end
	local now = os.clock()
	local at = launchedAt[player]
	if not at then
		launchedAt[player] = now
		local x, z = WorldConfig.rectCentre(WorldConfig.SPAWN)
		launched:FireClient(player, WorldConfig.cellToWorld(plotIndex, 1, x, z).Position)
	elseif now - at > LAUNCH_SECONDS then
		PlotService.sendHome(player)
	end
end

-- `launched` fires to a player with the point on their floor to land at.
function PoolService.start(launched: RemoteEvent)
	RunService.Heartbeat:Connect(FrameProbe.wrap("pools", function()
		for _, player in Players:GetPlayers() do
			check(player, launched)
		end
	end))
	Players.PlayerRemoving:Connect(function(player)
		launchedAt[player] = nil
	end)
end

return PoolService
