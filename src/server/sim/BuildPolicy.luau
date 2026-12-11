--!strict
-- What a player may build, and what it costs. EconomyService sets it: until then, everything is unlocked and free.

-- One thing a request does. Configuring, and moving within a floor, are always free, so they aren't listed. Moving to
-- another floor is a Remove and a Place.
export type Change = {
	kind: "Place" | "Remove" | "SetTier",
	typeId: string,
	floor: number,
	-- The tier it's placed at, removed at, or upgraded to.
	tier: number,
	-- Upgrades only: the tier it was.
	fromTier: number?,
	-- How many of this type were on that floor just before this change, counting the request's earlier ones and any
	-- still waiting for the next tick.
	owned: number,
}

export type Policy = {
	-- Whether a player may place a building of this type and tier, or upgrade one to it.
	isUnlocked: (player: Player, typeId: string, tier: number) -> boolean,
	-- The tier that buildings of this type are always placed at, whatever was asked for. They can't be upgraded one by
	-- one. Nil for the rest.
	fixedTier: (player: Player, typeId: string) -> number?,
	-- What a whole request costs, or pays back when it's below zero.
	price: (player: Player, changes: { Change }) -> number,
	-- Takes cash. False when they can't afford it, which refuses the request.
	charge: (player: Player, amount: number) -> boolean,
	-- Gives cash back.
	refund: (player: Player, amount: number) -> (),
}

-- None of these may yield.
local policy: Policy = {
	isUnlocked = function()
		return true
	end,
	fixedTier = function()
		return nil
	end,
	price = function()
		return 0
	end,
	charge = function()
		return true
	end,
	refund = function() end,
}

local BuildPolicy = {}

function BuildPolicy.set(newPolicy: Policy)
	policy = newPolicy
end

function BuildPolicy.get(): Policy
	return policy
end

return BuildPolicy
