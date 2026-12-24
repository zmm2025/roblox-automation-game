--!strict
-- The Offline Vault: pays players for what their factory earned while they were away.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local EconomyService = require(script.Parent.EconomyService)
local Net = require(ServerScriptService.Net)
local PlayerData = require(script.Parent.PlayerData)
local SavedLayout = require(ReplicatedStorage.Shared.rules.SavedLayout)
local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)
local TokenBucket = require(script.Parent.Parent.sim.TokenBucket)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local Vault = require(ReplicatedStorage.Shared.rules.Vault)

local OfflineService = {}

-- How often each player may claim.
local limits: { [Player]: TokenBucket.TokenBucket } = {}

local function welcome(player: Player, data: PlayerData.Data)
	limits[player] = TokenBucket.new(SyncConfig.CLAIM_LIMIT, os.clock())
	if data.seenAt > 0 then
		-- A save from before a sale lowered the rate can have one with nothing standing to earn it.
		local rate = if Vault.canEarn(SavedLayout.unpack(data.factory) :: { any }) then data.offlineRate else 0
		Vault.fill(data.vault, rate, PlayerData.now() - data.seenAt, data.upgrades)
	end
	if data.vault.cash > 0 then
		local permille, capHours = Upgrades.vault(data.upgrades)
		Net.OfflineVault.fire(player, {
			cash = data.vault.cash,
			seconds = data.vault.seconds,
			permille = permille,
			capHours = capHours,
		})
	end
end

-- Asking again does no harm, as it's empty by then.
local function claim(player: Player)
	local data, limit = PlayerData.get(player), limits[player]
	local cash = if data and limit and limit:take(os.clock()) then Vault.claim(data.vault) else 0
	if cash > 0 then
		EconomyService.giveCash(player, cash)
	end
end

function OfflineService.init()
	PlayerData.loaded:Connect(welcome)
	PlayerData.released:Connect(function(player)
		limits[player] = nil
	end)
end

function OfflineService.start()
	Net.ClaimVault.on(claim)
end

return OfflineService
