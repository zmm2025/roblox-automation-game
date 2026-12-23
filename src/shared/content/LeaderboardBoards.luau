--!strict
-- A shallow arc centred on the fallback pad, between the shaft and the event stage.
local Boards = {}

Boards.stands = {
	{ name = "LeaderboardDeepest", badge = "arrow", color = "#19D3C5", angle = 144 },
	{ name = "LeaderboardRichest", badge = "coins", color = "#FFC53D", angle = 120 },
	{ name = "LeaderboardRarest", badge = "gem", color = "#FA4FC7", angle = 96 },
}
Boards.badgeY = 12.7
Boards.spawnZ = 130
Boards.spawnYaw = -48

function Boards.position(angle: number): (number, number)
	local yaw = math.rad(angle)
	return 27 * math.sin(yaw), Boards.spawnZ + 27 * math.cos(yaw)
end

return Boards
