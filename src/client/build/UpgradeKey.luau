--!strict
-- What the upgrade key does: F, or Y on a gamepad. One press, one clear outcome. A press on a building whose price
-- isn't on the screen yet only shows it, and what changes, for nothing; a press once it has been shown buys it. Pure,
-- so the tests run it under Lune.
--   UpgradeKey.decide({ tool = "place", target = nil, pointed = 7, shown = nil, shownFor = 0 })  --> "show", 7

export type Facts = {
	-- The build tool in use.
	tool: string,
	-- The building picked, whose card already shows its upgrade's price.
	target: number?,
	-- The building pointed at.
	pointed: number?,
	-- The building whose upgrade is shown over it with its price, and for how long it has been, in seconds.
	shown: number?,
	shownFor: number,
}

-- "buy" upgrades the building; "show" takes up the upgrade tool to show its price; "toggle" turns the tool on or off.
export type Decision = "buy" | "show" | "toggle"

local UpgradeKey = {}

-- How long a price has to have been on the screen before a press buys: long enough to be seen, not to be waited for.
UpgradeKey.SEEN_SECONDS = 0.15

function UpgradeKey.decide(facts: Facts): (Decision, number?)
	if facts.target then
		return "buy", facts.target
	end
	local id = facts.pointed
	if id == nil then
		return "toggle", nil
	end
	local isShown = facts.tool == "upgrade" and facts.shown == id and facts.shownFor >= UpgradeKey.SEEN_SECONDS
	return if isShown then "buy" else "show", id
end

-- Whether holding the key may go on to buy the next building it sweeps over: only once that one's price is showing.
function UpgradeKey.canSweep(facts: Facts): boolean
	return facts.tool == "upgrade"
		and facts.pointed ~= nil
		and facts.shown == facts.pointed
		and facts.shownFor >= UpgradeKey.SEEN_SECONDS
end

return UpgradeKey
