--!strict
-- How many of each player's friends are in the server.

local Players = game:GetService("Players")

local Friends = {}

-- The friends here of each player here.
local friends: { [Player]: { [Player]: boolean } } = {}

local function areFriends(a: Player, b: Player): boolean
	local ok, result = pcall(function()
		return a:IsFriendsWithAsync(b.UserId)
	end)
	return ok and result
end

local function add(player: Player)
	if friends[player] then
		return
	end
	friends[player] = {}
	for other in friends do
		if other ~= player then
			task.spawn(function()
				-- Either could have left while this was being looked up.
				if areFriends(player, other) and friends[player] and friends[other] then
					friends[player][other] = true
					friends[other][player] = true
				end
			end)
		end
	end
end

function Friends.count(player: Player): number
	local count = 0
	local list = friends[player]
	if list then
		for _ in list do
			count += 1
		end
	end
	return count
end

function Friends.start()
	Players.PlayerAdded:Connect(add)
	Players.PlayerRemoving:Connect(function(player)
		friends[player] = nil
		for _, list in friends do
			list[player] = nil
		end
	end)
	for _, player in Players:GetPlayers() do
		add(player)
	end
end

return Friends
