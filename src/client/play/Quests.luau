--!strict
-- The player's side of a Core Quest's two buttons: claiming one whose target is met, and breaking through to the next
-- layer once it is ready. The server checks both and does nothing if they come too soon.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Net)
local Store = require("../state/Store")

local Quests = {}

-- Not twice by accident.
local WAIT_SECONDS = 0.6

local lastAt = -math.huge

local function isOff(): boolean
	local now = os.clock()
	if now - lastAt < WAIT_SECONDS then
		return true
	end
	lastAt = now
	return false
end

-- Whether the quest on the card is waiting to be claimed. While the one before it is still being celebrated, it isn't on
-- the card yet.
function Quests.isClaimable(): boolean
	local order = Store.order()
	return order ~= nil and order.claimable == true and Store.questPhase() ~= "done"
end

-- The layer waiting for the player to break through to, or nil.
function Quests.readyLayer(): number?
	local order = Store.order()
	return if order and order.ready then order.nextLayer else nil
end

function Quests.claim()
	if Quests.isClaimable() and not isOff() then
		Net.ClaimQuest.fire()
	end
end

-- The ride starts when the server opens the layer. Nothing is left open in front of it.
function Quests.breakThrough()
	if Quests.readyLayer() == nil or isOff() then
		return
	end
	Store.closeScreen()
	Store.setBuildActive(false)
	Net.BreakThrough.fire()
end

return Quests
