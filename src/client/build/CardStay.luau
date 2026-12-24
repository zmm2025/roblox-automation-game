--!strict
-- When the inspect card (see Inspect) lets go of the building it is about. While the pointer is on the building, or on
-- the card, it stays. A card with buttons waits a moment for a mouse that has left the building, and goes on waiting while
-- that keeps coming closer. And no card outlives its building, or stays once the player is on another floor. No Roblox
-- APIs, so the tests run it under Lune.

-- A building as the card found it: which one, and where it stands.
export type Building = { typeId: string, floor: number, x: number, z: number }

-- The mouse's way from a building to its card: when it left the building, how near the card it has been since, in design
-- pixels, and when it last came nearer.
export type Way = { leftAt: number, nearest: number?, nearerAt: number }

local CardStay = {}

-- How long the card waits for the mouse from when it left the building, and again each time it comes nearer.
CardStay.WAIT_SECONDS = 0.5
-- The longest it waits in all, however the mouse moves.
CardStay.MOST_SECONDS = 2
-- How much nearer counts, in design pixels, so that a hand that shakes doesn't.
CardStay.NEARER = 4

function CardStay.newWay(): Way
	return { leftAt = -math.huge, nearest = nil, nearerAt = -math.huge }
end

-- The mouse is on the building: its way to the card starts from here.
function CardStay.onBuilding(way: Way, now: number)
	way.leftAt, way.nearest, way.nearerAt = now, nil, now
end

-- Whether a card with buttons waits for a mouse that is between its building and it (see CardSpot.onTheWay), `away` from
-- the card's nearest edge.
function CardStay.waits(way: Way, now: number, away: number): boolean
	if way.nearest == nil then
		way.nearest = away
	elseif away <= way.nearest - CardStay.NEARER then
		way.nearest, way.nearerAt = away, now
	end
	return now - way.nearerAt < CardStay.WAIT_SECONDS and now - way.leftAt < CardStay.MOST_SECONDS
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
