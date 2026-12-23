--!strict
-- A shallow arc centred on the fallback pad, outside the glowing walkway.
local Boards = {}

Boards.stands = {
	{ name = "LeaderboardDeepest", badge = "arrow", color = "#19D3C5", angle = 40 },
	{ name = "LeaderboardRichest", badge = "coins", color = "#FFC53D", angle = 22 },
	{ name = "LeaderboardRarest", badge = "gem", color = "#FA4FC7", angle = 4 },
}
Boards.badgeY = 12.7
Boards.spawnZ = 130

function Boards.position(angle: number): (number, number)
	local yaw = math.rad(angle)
	return 33 * math.sin(yaw), Boards.spawnZ + 33 * math.cos(yaw)
end

return Boards
