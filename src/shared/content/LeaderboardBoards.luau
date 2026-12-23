--!strict
-- A shallow arc centred on the fallback pad, between the shaft and the event stage.
local Boards = {}

Boards.stands = {
	{ name = "LeaderboardDeepest", badge = "arrow", color = "#19D3C5", angle = 153 },
	{ name = "LeaderboardRichest", badge = "coins", color = "#FFC53D", angle = 132 },
	{ name = "LeaderboardRarest", badge = "gem", color = "#FA4FC7", angle = 111 },
}
Boards.badgeY = 14
Boards.spawnX = 8
Boards.spawnZ = 137
Boards.spawnYaw = -48

function Boards.position(angle: number): (number, number)
	local yaw = math.rad(angle)
	return Boards.spawnX + 30 * math.sin(yaw), Boards.spawnZ + 30 * math.cos(yaw)
end

return Boards
