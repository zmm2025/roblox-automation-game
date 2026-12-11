--!strict
-- The Offline Vault: what a factory earned while its owner was away, until they collect it.

local Content = require("../content/Content")
local Upgrades = require("./Upgrades")
local Wallet = require("./Wallet")

-- Plain data, to be saved as it is. The cash is whole.
export type State = {
	cash: number,
	-- How long it has been filling, in seconds.
	seconds: number,
}

local Vault = {}

function Vault.new(): State
	return { cash = 0, seconds = 0 }
end

-- Adds what a factory earned in time away, on top of anything not collected last time. `rate` is its cash per second
-- when its owner left. Returns what it added, which is nothing for a moment away.
function Vault.fill(vault: State, rate: number, awaySeconds: number, levels: Upgrades.Levels): number
	if awaySeconds < Content.tuning.vault.leastSeconds then
		return 0
	end
	local cash = Wallet.offlinePay(rate, awaySeconds, levels)
	if cash > 0 then
		vault.cash += cash
		vault.seconds += awaySeconds
	end
	return cash
end

-- Empties it. Returns the cash that was in it.
function Vault.claim(vault: State): number
	local cash = vault.cash
	vault.cash = 0
	vault.seconds = 0
	return cash
end

return Vault
