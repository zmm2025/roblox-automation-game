--!strict
-- What is kept about each player, from one visit to the next. Nothing else may hold on to it: ask for it each time, as
-- it can go at any moment.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FrameProbe = require(script.Parent.Parent.sim.FrameProbe)
local SaveShape = require(script.Parent.Parent.save.SaveShape)
local SaveTypes = require(script.Parent.Parent.save.SaveTypes)
local Saves = require(script.Parent.Parent.save.Saves)
local Signal = require(ReplicatedStorage.Packages.Signal)
local Strings = require(ReplicatedStorage.Shared.content.Strings)

export type Data = SaveShape.Data

type Event<T...> = {
	Fire: (self: any, T...) -> (),
	Connect: (self: any, handler: (T...) -> ()) -> { Disconnect: (self: any) -> () },
}

local PlayerData = {}

-- None of what listens to these may yield.

-- Fires with (player, data) once a player's data is here. They may not have a plot yet.
PlayerData.loaded = (Signal.new() :: any) :: Event<Player, Data>
-- Fires with (player, data) each time it's about to be saved, which is the time to bring it up to date.
PlayerData.saving = (Signal.new() :: any) :: Event<Player, Data>
-- Fires with (player) once their data has been let go of, or they leave without ever getting it. May fire twice.
PlayerData.released = (Signal.new() :: any) :: Event<Player>

local keeper: SaveTypes.Keeper? = nil
local sessions: { [Player]: SaveTypes.Session } = {}
-- Players whose data is on its way.
local loading: { [Player]: true } = {}
-- Players who are leaving.
local leaving: { [Player]: true } = {}
-- How far ahead the clock is, for testing.
local skipped = 0

-- The time, in seconds, by a clock that carries on between servers.
function PlayerData.now(): number
	return os.time() + skipped
end

-- For testing. Pretends that some time has passed.
function PlayerData.skipTime(seconds: number)
	skipped += seconds
end

local function saving(player: Player)
	local session = sessions[player]
	if session then
		local start = os.clock()
		PlayerData.saving:Fire(player, session.data)
		FrameProbe.add("save.gather", os.clock() - start)
		session.data.seenAt = PlayerData.now()
		session.data.saves += 1
	end
end

-- Their save isn't this server's any more.
local function ended(player: Player)
	if sessions[player] == nil then
		return
	end
	sessions[player] = nil
	PlayerData.released:Fire(player)
	-- Another server has it, so nothing they do here would be kept.
	if not leaving[player] then
		player:Kick(Strings.save.ended)
	end
end

-- Gets a player's data. Yields. Without it they can't play, so they have to leave if it can't be had.
function PlayerData.load(player: Player)
	local from = keeper
	if from == nil or sessions[player] or loading[player] then
		return
	end
	loading[player] = true
	local session = from.open(player.UserId, {
		saving = function()
			saving(player)
		end,
		ended = function()
			ended(player)
		end,
	}, function()
		return loading[player] ~= nil
	end)
	if loading[player] == nil then
		-- They left while it was on its way. Nothing has been changed.
		if session then
			session.finish()
		end
		return
	end
	loading[player] = nil
	if session == nil then
		player:Kick(Strings.save.loadFailed)
		return
	end
	local data, reason = SaveShape.read(session.data)
	if data == nil then
		warn(`[Deepbelt] {player.UserId}'s save can't be used: {reason}`)
		session.finish()
		player:Kick(if reason == SaveShape.Reason.TooNew then Strings.save.tooNew else Strings.save.loadFailed)
		return
	end
	session.data = data
	sessions[player] = session
	local start = os.clock()
	PlayerData.loaded:Fire(player, data)
	FrameProbe.add("join.loaded", os.clock() - start)
end

-- Saves a player's data and lets go of it, as they leave.
function PlayerData.release(player: Player)
	loading[player] = nil
	local session = sessions[player]
	if session then
		leaving[player] = true
		session.finish()
		leaving[player] = nil
	else
		PlayerData.released:Fire(player)
	end
end

-- A player's data, or nil before it's loaded and after they leave.
function PlayerData.get(player: Player): Data?
	local session = sessions[player]
	return if session then session.data else nil
end

-- Saves a player's data soon. It's saved every few minutes and when they leave without this, so only for what they
-- would hate to lose.
function PlayerData.save(player: Player)
	local session = sessions[player]
	if session then
		session.save()
	end
end

function PlayerData.init()
	-- This early, so that nobody can leave unnoticed.
	Players.PlayerRemoving:Connect(PlayerData.release)
end

-- Call once everything is listening to the signals above.
function PlayerData.start()
	task.spawn(function()
		local chosen = Saves.choose()
		keeper = chosen
		print(`[Deepbelt] saves are kept in {chosen.name}`)
		Players.PlayerAdded:Connect(PlayerData.load)
		for _, player in Players:GetPlayers() do
			task.spawn(PlayerData.load, player)
		end
	end)
end

return PlayerData
