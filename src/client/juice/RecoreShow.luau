--!strict
-- What the sequence after a Recore shows. The Core Drill's crown grows at every Recore; the Star Beacon only exists once
-- the finale has lit it, so a Recore before that shows the Core alone, with no Beacon and no title over it.

local RecoreShow = {}

export type Show = "grow" | "flare" | "none"

export type Plan = {
	-- The Core's crown grows.
	core: boolean,
	-- What the Beacon does: grows from `from` to `tier`, lights once more, or isn't shown.
	beacon: Show,
	from: number,
	tier: number,
}

-- `grew` is whether the Core grew, `from` and `to` what the server said of the Beacon (nil when it said nothing), and
-- `beacon` the Beacon's tier as the player's progress has it. Nil when there is nothing to show.
function RecoreShow.plan(grew: boolean, from: number?, to: number?, beacon: number): Plan?
	local tier = to or beacon
	local shown: Show = "none"
	if tier >= 1 then
		shown = if from ~= nil and tier > from then "grow" else "flare"
	end
	if not grew and (shown == "none" or to == nil) then
		return nil
	end
	local plan: Plan = { core = grew, beacon = shown, from = from or tier, tier = math.max(tier, 0) }
	return plan
end

return RecoreShow
