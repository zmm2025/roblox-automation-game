--!strict
-- What is kept about each player. Nothing else may hold on to it: ask for it each time, as it can go at any moment.
--
-- For now it's only in memory, so a player starts again each time they join. To save it, change `fetch` and `store` to
-- start and end a session of their profile, whose Data is a Data. Both may yield.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Codex = require(ReplicatedStorage.Shared.rules.Codex)
local Progress = require(ReplicatedStorage.Shared.rules.Progress)
local Signal = require(ReplicatedStorage.Packages.Signal)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local Wallet = require(ReplicatedStorage.Shared.rules.Wallet)

-- Plain data, so that it can be saved as it is.
export type Data = {
	-- Goes up when the shape of this changes.
	version: number,
	wallet: Wallet.State,
	progress: Progress.State,
	upgrades: Upgrades.Levels,
	codex: Codex.State,
}

type Event<T...> = {
	Fire: (self: any, T...) -> (),
	Connect: (self: any, handler: (T...) -> ()) -> { Disconnect: (self: any) -> () },
}

local VERSION = 1

local PlayerData = {}

-- Fires with (player, data) once a player's data is here. They may not have a plot yet.
PlayerData.loaded = (Signal.new() :: any) :: Event<Player, Data>
-- Fires with (player, data) just before it goes: the last chance to write to it.
PlayerData.releasing = (Signal.new() :: any) :: Event<Player, Data>

local held: { [Player]: Data } = {}

local function blank(): Data
	return {
		version = VERSION,
		wallet = Wallet.new(),
		progress = Progress.new(),
		upgrades = Upgrades.new(),
		codex = Codex.new(),
	}
end

-- A player's data from their last visit, or a new player's.
local function fetch(_player: Player): Data
	return blank()
end

local function store(_player: Player, _data: Data) end

local function load(player: Player)
	if held[player] then
		return
	end
	local data = fetch(player)
	-- They may have left while it was on its way.
	if player.Parent then
		held[player] = data
		PlayerData.loaded:Fire(player, data)
	else
		store(player, data)
	end
end

local function release(player: Player)
	local data = held[player]
	if data then
		PlayerData.releasing:Fire(player, data)
		held[player] = nil
		store(player, data)
	end
end

-- A player's data, or nil before it's loaded and after they leave.
function PlayerData.get(player: Player): Data?
	return held[player]
end

function PlayerData.init() end

-- Call once everything is listening to the signals above.
function PlayerData.start()
	Players.PlayerAdded:Connect(load)
	Players.PlayerRemoving:Connect(release)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
end

return PlayerData
