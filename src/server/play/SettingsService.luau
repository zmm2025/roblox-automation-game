--!strict
-- Keeps what players choose for themselves, which is how loud each kind of sound is for now, and what the game remembers
-- about how they play (rules/Remembered): their Build bar's order, the notes and tips they've had, and their last floor.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ServerScriptService.Net)
local PlayerData = require(script.Parent.PlayerData)
local Remembered = require(ReplicatedStorage.Shared.rules.Remembered)
local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)
local TokenBucket = require(script.Parent.Parent.sim.TokenBucket)
local Volumes = require(ReplicatedStorage.Shared.rules.Volumes)

local SettingsService = {}

local limits: { [Player]: TokenBucket.TokenBucket } = {}
local memoryLimits: { [Player]: TokenBucket.TokenBucket } = {}

local function welcome(player: Player, data: PlayerData.Data)
	limits[player] = TokenBucket.new(SyncConfig.VOLUMES_LIMIT, os.clock())
	memoryLimits[player] = TokenBucket.new(SyncConfig.REMEMBERED_LIMIT, os.clock())
	Net.Volumes.fire(player, Volumes.clean(data.settings))
	Net.Remembered.fire(player, Remembered.clean(data.remembered))
end

local function setVolumes(player: Player, message: any)
	local data, limit = PlayerData.get(player), limits[player]
	if data and limit and limit:take(os.clock()) then
		Volumes.write(data.settings, Volumes.clean(message))
	end
end

local function setRemembered(player: Player, message: any)
	local data, limit = PlayerData.get(player), memoryLimits[player]
	if data and limit and limit:take(os.clock()) then
		Remembered.write(data.remembered, Remembered.clean(message))
	end
end

function SettingsService.init()
	PlayerData.loaded:Connect(welcome)
	PlayerData.released:Connect(function(player)
		limits[player] = nil
		memoryLimits[player] = nil
	end)
end

function SettingsService.start()
	Net.SetVolumes.on(setVolumes)
	Net.SetRemembered.on(setRemembered)
end

return SettingsService
