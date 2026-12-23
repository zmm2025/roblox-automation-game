--!strict
-- Works out the three Top Level leaderboards for the players in this server (see rules/Leaderboards) and sends them to
-- every client, no more often than every few seconds and only when they have changed, and to each player who joins.
-- Clients draw them (see client/play/Leaderboards). Nothing here is saved, and nothing is paid out.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Leaderboards = require(ReplicatedStorage.Shared.rules.Leaderboards)
local Net = require(ServerScriptService.Net)
local PlayerData = require(script.Parent.PlayerData)
local Strings = require(ReplicatedStorage.Shared.content.Strings)

local LeaderboardService = {}

-- The deepest layer each player was last seen at, and when, by a count that only goes up.
local reached: { [Player]: { deepest: number, at: number } } = {}
local count = 0
local sent: Leaderboards.Boards? = nil
-- Players who haven't been sent the boards yet.
local waiting: { [Player]: true } = {}
-- For Studio: players who aren't there.
local pretend: { Leaderboards.Standing } = {}

-- When a player was first seen at the layer they are at now.
local function reachedAt(player: Player, deepest: number): number
	local seen = reached[player]
	if seen == nil or seen.deepest ~= deepest then
		count += 1
		seen = { deepest = deepest, at = count }
		reached[player] = seen
	end
	return seen.at
end

local function standings(): { Leaderboards.Standing }
	local list: { Leaderboards.Standing } = {}
	for _, player in Players:GetPlayers() do
		local data = PlayerData.get(player)
		if data then
			local deepest = Leaderboards.reached(data.progress)
			table.insert(
				list,
				Leaderboards.standing(player.UserId, player.DisplayName, data, reachedAt(player, deepest))
			)
		end
	end
	for _, standing in pretend do
		table.insert(list, standing)
	end
	return list
end

local function message(boards: Leaderboards.Boards): any
	return { deepest = boards.deepest, richest = boards.richest, rarest = boards.rarest }
end

-- Sends the boards to everyone if they have changed, and to whoever hasn't had them.
local function update()
	local boards = Leaderboards.build(standings())
	if not Leaderboards.same(boards, sent) then
		sent = boards
		table.clear(waiting)
		Net.Leaderboards.fireAll(message(boards))
		return
	end
	for player in waiting do
		if player.Parent == Players then
			Net.Leaderboards.fire(player, message(boards))
		end
	end
	table.clear(waiting)
end

-- For Studio: stand-ins for other players, `many` of them, with figures spread out over the boards. 0 takes them away.
function LeaderboardService.pretend(many: number)
	table.clear(pretend)
	local names = Strings.debug.pretendNames
	local looks: { { deepest: number, recores: number, lifetime: number, find: Leaderboards.Find? } } = {
		{ deepest = 6, recores = 2, lifetime = 48_700_000, find = { item = "pocket_star", variant = "prismatic" } },
		{ deepest = 5, recores = 1, lifetime = 3_250_000, find = { item = "gem_mythic", variant = "golden" } },
		{ deepest = 4, recores = 0, lifetime = 412_000, find = { item = "heat_engine", variant = "shiny" } },
		{ deepest = 3, recores = 0, lifetime = 65_100, find = { item = "gem_legendary", variant = "none" } },
		{ deepest = 2, recores = 0, lifetime = 2_480, find = nil },
	}
	for index = 1, math.clamp(many, 0, #looks) do
		local look = looks[index]
		table.insert(pretend, {
			user = -1000 - index,
			name = names[index] or `Miner{index}`,
			deepest = look.deepest,
			recores = look.recores,
			reachedAt = -index,
			lifetime = look.lifetime,
			find = look.find,
		})
	end
	update()
end

-- What is on the boards now, for tests.
function LeaderboardService.state(): Leaderboards.Boards
	return Leaderboards.build(standings())
end

function LeaderboardService.init()
	PlayerData.loaded:Connect(function(player)
		waiting[player] = true
	end)
	PlayerData.released:Connect(function(player)
		reached[player] = nil
		waiting[player] = nil
	end)
end

function LeaderboardService.start()
	task.spawn(function()
		while true do
			task.wait(Leaderboards.SEND_SECONDS)
			update()
		end
	end)
end

return LeaderboardService
