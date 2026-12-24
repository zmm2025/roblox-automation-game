--!strict
-- How many messages of any kind a player may send. Each kind has a limit of its own in the service that takes it, but
-- by then the message has been read and a thread started for it, which adds up when one packet holds a hundred thousand
-- of them. The server's half of build/net asks this before it reads each one: see generateNet in scripts/lib.mjs.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)
local TokenBucket = require(script.Parent.TokenBucket)

local Flood = {}

local limits: { [Player]: TokenBucket.TokenBucket } = {}

-- Whether to read a player's next message. When not, the rest of its packet is dropped too.
function Flood.allows(player: Player): boolean
	local known: TokenBucket.TokenBucket? = limits[player]
	if known then
		return known:take(os.clock())
	elseif player.Parent == nil then
		-- They have left.
		return false
	end
	local limit = TokenBucket.new(SyncConfig.MESSAGE_LIMIT, os.clock())
	limits[player] = limit
	return limit:take(os.clock())
end

Players.PlayerRemoving:Connect(function(player)
	limits[player] = nil
end)

return Flood
