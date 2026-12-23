--!strict
-- When the inspect card (see Inspect) lets go of the building it is about. While the pointer is on the building, or on
-- the card, it stays. A card with buttons waits a moment for a mouse that has left the building and is on its way over to
-- it. And no card outlives its building, or stays once the player is on another floor. No Roblox APIs, so the tests run it
-- under Lune.

-- A building as the card found it: which one, and where it stands.
export type Building = { typeId: string, floor: number, x: number, z: number }

local CardStay = {}

-- How long the card waits for the mouse, from when it left the building.
CardStay.WAIT_SECONDS = 0.5

-- Whether a card with buttons waits for a mouse that isn't on its building or on it: `leftFor` is how long ago it left
-- the building, and `onTheWay` whether it is between that and the card (see CardSpot.onTheWay).
function CardStay.waits(leftFor: number, onTheWay: boolean): boolean
	return onTheWay and leftFor < CardStay.WAIT_SECONDS
end

-- Whether a card about `building`, on plot `plotIndex`, has to go: `here` is what has its id now, if anything, and
-- `standingPlot` and `standingFloor` are where the player is. A Recore can give the id to something else.
function CardStay.isLeft(
	building: Building,
	plotIndex: number,
	here: Building?,
	standingPlot: number?,
	standingFloor: number?
): boolean
	return here == nil
		or here.typeId ~= building.typeId
		or here.floor ~= building.floor
		or here.x ~= building.x
		or here.z ~= building.z
		or standingPlot ~= plotIndex
		or standingFloor ~= building.floor
end

return CardStay
