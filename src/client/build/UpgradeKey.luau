--!strict
-- After an upgrade in the Upgrade tool, the building's next price waits before it shows over it again. Pure, so the
-- tests run it under Lune.
--   UpgradeKey.rest({ upgraded = 7, spot = "1 4 5", pointed = 7, pointedSpot = "1 4 5", redrawing = false, awayFor = 0 })
--     --> "keep"

local UpgradeKey = {}

-- After an upgrade, its next price stays put away so that the upgrade says one thing: that it worked. While its model
-- is drawn again with its new tier, the pointer goes through it to whatever is behind, or to nothing, for a moment.
export type Rest = {
	-- The building upgraded, and where it stands.
	upgraded: number,
	spot: string,
	-- The building pointed at now, and where it stands, if the preview knows it.
	pointed: number?,
	pointedSpot: string?,
	-- Whether its model is being drawn again.
	redrawing: boolean,
	-- How long the pointer has been on nothing, or on a building that the preview doesn't know.
	awayFor: number,
}

-- How long the pointer can be on nothing before that counts as pointing away.
UpgradeKey.AWAY_SECONDS = 0.6

-- "keep" puts the next price away still; "wait" too, while the pointer is on nothing for a moment; "drop" shows it
-- again, as the player points at another building or away.
function UpgradeKey.rest(rest: Rest): "keep" | "wait" | "drop"
	if rest.pointed == rest.upgraded or rest.pointedSpot == rest.spot or rest.redrawing then
		return "keep"
	elseif rest.pointed == nil or rest.pointedSpot == nil then
		return if rest.awayFor > UpgradeKey.AWAY_SECONDS then "drop" else "wait"
	end
	return "drop"
end

return UpgradeKey
