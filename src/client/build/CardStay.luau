--!strict
-- When the inspect card (see Inspect) lets go of the building it is about. A card with buttons waits while the mouse is
-- on its way over to it, and on its way means moving: a mouse at rest has stopped somewhere else. And no card outlives
-- its building, or stays once the player is on another floor. No Roblox APIs, so the tests run it under Lune.
--   local motion = CardStay.newMotion()
--   CardStay.isMoving(motion, now, point) -- every frame

export type Point = { x: number, y: number }

-- Where the mouse was when it last moved, and when that was.
export type Motion = { point: Point?, at: number }

-- A building as the card found it: which one, and where it stands.
export type Building = { typeId: string, floor: number, x: number, z: number }

local CardStay = {}

-- How long the mouse can rest on its way to the card before the card goes.
CardStay.REST_SECONDS = 0.5
-- How far it has to go to count as moving, in pixels: less is a hand that trembles.
CardStay.MOVE = 2

function CardStay.newMotion(): Motion
	return { point = nil, at = -math.huge }
end

-- Whether the mouse has moved in the last REST_SECONDS. Slow moves add up, so a slow hand is still moving.
function CardStay.isMoving(self: Motion, now: number, point: Point): boolean
	local last = self.point
	if last == nil or math.max(math.abs(point.x - last.x), math.abs(point.y - last.y)) >= CardStay.MOVE then
		self.point = { x = point.x, y = point.y }
		self.at = now
	end
	return now - self.at < CardStay.REST_SECONDS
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
