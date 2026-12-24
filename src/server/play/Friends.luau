--!strict
-- Which of each player's friends are in the server.

local Players = game:GetService("Players")

local Friends = {}

-- The friends here of each player here, in the order they were found.
local friends: { [Player]: { Player } } = {}
-- For Studio: the names of friends who aren't there. See Friends.pretend.
local pretend: { [Player]: { string } } = {}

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
					table.insert(friends[player], other)
					table.insert(friends[other], player)
				end
			end)
		end
	end
end

function Friends.count(player: Player): number
	local list, standIns = friends[player], pretend[player]
	return (if list then #list else 0) + (if standIns then #standIns else 0)
end

-- The names they go by, the last to come last.
function Friends.names(player: Player): { string }
	local names = {}
	local list, standIns = friends[player], pretend[player]
	if list then
		for _, friend in list do
			table.insert(names, (friend :: any).DisplayName or friend.Name)
		end
	end
	if standIns then
		table.move(standIns, 1, #standIns, #names + 1, names)
	end
	return names
end

-- For Studio: gives a player friends who aren't there, by name, in place of any they were given before.
function Friends.pretend(player: Player, names: { string })
	if friends[player] then
		pretend[player] = table.clone(names)
	end
end

function Friends.start()
	Players.PlayerAdded:Connect(add)
	Players.PlayerRemoving:Connect(function(player)
		friends[player] = nil
		pretend[player] = nil
		for _, list in friends do
			local index = table.find(list, player)
			if index then
				table.remove(list, index)
			end
		end
	end)
	for _, player in Players:GetPlayers() do
		add(player)
	end
end

return Friends
