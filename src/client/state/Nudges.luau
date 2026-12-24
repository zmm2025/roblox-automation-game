--!strict
-- When the game last drew the player's eye to something they may do but don't have to: a mark on the Shop button
-- (play/ShopWatch) or a tip (state/Tips). They share this so that no two come close together.

local Nudges = {}

-- The least time between one and the next.
Nudges.APART_SECONDS = 20

local last = -math.huge

-- One has just come up.
function Nudges.said()
	last = os.clock()
end

-- How long until the next may come: 0 when it may now.
function Nudges.left(): number
	return math.max(0, last + Nudges.APART_SECONDS - os.clock())
end

return Nudges
