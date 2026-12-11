--!strict
-- Keeps what players choose for themselves, which is how loud each kind of sound is for now.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ServerScriptService.Net)
local PlayerData = require(script.Parent.PlayerData)
local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)
local TokenBucket = require(script.Parent.Parent.sim.TokenBucket)
local Volumes = require(ReplicatedStorage.Shared.rules.Volumes)

local SettingsService = {}

local limits: { [Player]: TokenBucket.TokenBucket } = {}

local function welcome(player: Player, data: PlayerData.Data)
	limits[player] = TokenBucket.new(SyncConfig.VOLUMES_LIMIT, os.clock())
	Net.Volumes.fire(player, Volumes.clean(data.settings))
end

local function setVolumes(player: Player, message: any)
	local data, limit = PlayerData.get(player), limits[player]
	if data and limit and limit:take(os.clock()) then
		Volumes.write(data.settings, Volumes.clean(message))
	end
end

function SettingsService.init()
	PlayerData.loaded:Connect(welcome)
	PlayerData.released:Connect(function(player)
		limits[player] = nil
	end)
end

function SettingsService.start()
	Net.SetVolumes.on(setVolumes)
end

return SettingsService
