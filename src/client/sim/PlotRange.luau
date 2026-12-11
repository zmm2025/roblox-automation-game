--!strict
-- Which plots are close enough to mirror.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local PlotRange = {}

local function outside(value: number, least: number, most: number): number
	return math.max(least - value, value - most, 0)
end

-- How far a position is from a plot's open floors. 0 is inside.
function PlotRange.distance(plotIndex: number, position: WorldConfig.Position, floors: number): number
	local x, y, z = WorldConfig.worldToPlotXYZ(plotIndex, position)
	local bottom = -(floors - 1) * WorldConfig.FLOOR_HEIGHT - WorldConfig.SLAB_THICKNESS
	local dx = outside(x, 0, WorldConfig.FLOOR_SIZE)
	local dy = outside(y, bottom, WorldConfig.FLOOR_HEIGHT)
	local dz = outside(z, 0, WorldConfig.FLOOR_SIZE)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Whether to mirror a plot that is `distance` studs away, and when the player got too far from it, to pass back in
-- next time.
function PlotRange.wants(subscribed: boolean, distance: number, leftAt: number?, now: number): (boolean, number?)
	if not subscribed then
		return distance <= SyncConfig.SUBSCRIBE_STUDS, nil
	elseif distance <= SyncConfig.UNSUBSCRIBE_STUDS then
		return true, nil
	end
	local since = leftAt or now
	return now - since < SyncConfig.UNSUBSCRIBE_SECONDS, since
end

return PlotRange
