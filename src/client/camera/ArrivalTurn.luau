--!strict
-- Whether a ride may turn the player's camera, and to where. No Roblox APIs, so the tests run it under Lune.

local ArrivalTurn = {}

-- The player counts as looking round for this long after the view last turned.
ArrivalTurn.QUIET_SECONDS = 0.25

export type Now = {
	-- The follow camera has it: no camera scene, and no drag that holds it still.
	following: boolean,
	building: boolean,
	-- Holding the button that turns it, even if it isn't turning.
	holding: boolean,
	-- Since the view last turned.
	quiet: number,
}

function ArrivalTurn.allowed(now: Now): boolean
	return now.following and not now.building and not now.holding and now.quiet >= ArrivalTurn.QUIET_SECONDS
end

-- The way to look, along a level direction one stud long, as far up or down as before.
function ArrivalTurn.look(lookY: number, facingX: number, facingZ: number): (number, number, number)
	local level = math.sqrt(math.max(1 - lookY ^ 2, 0))
	return facingX * level, lookY, facingZ * level
end

return ArrivalTurn
