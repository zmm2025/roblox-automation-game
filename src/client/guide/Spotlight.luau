--!strict
-- An upgrade that a quest has just put on sale, for a while: the guide points at the Shop for it, and once the Shop is
-- open at its row, if it is something the player can buy. A new building isn't pointed at: an unlock isn't an order.

local Spotlight = {}

local SECONDS = 10

local upgrade: string? = nil
-- Its level when it went on sale, to tell when it has been bought.
local level = 1
local endsAt = 0

function Spotlight.showUpgrade(id: string, current: number)
	upgrade, level, endsAt = id, current, os.clock() + SECONDS
end

-- Keeps it up for at least this much longer.
function Spotlight.keep(seconds: number)
	endsAt = math.max(endsAt, os.clock() + seconds)
end

function Spotlight.stop()
	upgrade = nil
end

-- The upgrade being pointed out.
function Spotlight.current(): string?
	if os.clock() > endsAt then
		Spotlight.stop()
	end
	return upgrade
end

-- Its level when it went on sale.
function Spotlight.level(): number
	return level
end

return Spotlight
