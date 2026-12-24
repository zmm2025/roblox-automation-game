--!strict
-- What is saved about each player, and how to bring an old save up to date.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Codex = require(ReplicatedStorage.Shared.rules.Codex)
local Progress = require(ReplicatedStorage.Shared.rules.Progress)
local Remembered = require(ReplicatedStorage.Shared.rules.Remembered)
local SavedLayout = require(ReplicatedStorage.Shared.rules.SavedLayout)
local Tracks = require(ReplicatedStorage.Shared.content.Upgrades)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local Vault = require(ReplicatedStorage.Shared.rules.Vault)
local Volumes = require(ReplicatedStorage.Shared.rules.Volumes)
local Wallet = require(ReplicatedStorage.Shared.rules.Wallet)

-- Plain data: only strings, numbers, booleans, and tables that are either lists or have string keys.
export type Data = {
	version: number,
	wallet: Wallet.State,
	progress: Progress.State,
	upgrades: Upgrades.Levels,
	codex: Codex.State,
	-- What is built on the plot. Out of date while its owner is here.
	factory: SavedLayout.Floors,
	-- The floors from before a Recore, packed the same way.
	blueprints: SavedLayout.Floors,
	-- Sound volumes (rules/Volumes) and anything else a player chooses for themselves.
	settings: { [string]: any },
	-- How fast the factory was earning when its owner was last here, in cash per second, and when that was, by the
	-- server's clock. 0 for a new player.
	offlineRate: number,
	-- What the next visit's rate starts from, and how many seconds it was measured over: see Wallet.carried. Not in a new
	-- player's save or in one from before they were kept, so `blank` leaves them out too.
	offlineMean: number?,
	offlineSeconds: number?,
	seenAt: number,
	-- Tells this save from every other: ProfileSaves gives it a new one each time it's saved after being played.
	stamp: string,
	vault: Vault.State,
	-- The Build bar's order, the notes and tips already had, and the floor they were last on: see rules/Remembered.
	remembered: Remembered.State,
}

-- Changes a save from one version into the next. Errors if it can't.
export type Migration = (data: any) -> ()

local SaveShape = {
	-- Goes up by one when old saves need changing to fit. A new field doesn't need that: it's filled in from `blank`.
	-- New buildings, Levels and upgrade levels do, with a migration that does nothing, so that servers from before them
	-- turn the save away instead of dropping them. A test checks: see tests/savedcontent.luau.
	VERSION = 2,
}

-- How many Core Quests each layer had before version 2.
local SEVEN_QUESTS = { 7, 7, 7, 7, 7, 7 }

-- The one at [1] takes a save from version 1 to version 2, and so on. Never change or remove one. When a building
-- leaves the game, take it out of `factory` in one of these and pay for it there, as its price will be gone.
local MIGRATIONS: { Migration } = {
	-- Every quest has one goal now, and the layers have other quests: see Progress.refit.
	function(data)
		local progress = data.progress
		if type(progress) ~= "table" or type(progress.layers) ~= "table" then
			return
		end
		for key, value in Progress.new() :: any do
			if progress[key] == nil then
				progress[key] = (SaveShape :: any).copy(value)
			end
		end
		for _, layer in progress.layers do
			layer.quest = layer.quest or 1
			layer.sold = layer.sold or 0
		end
		data.upgrades = data.upgrades or Upgrades.new()
		for _, unlock in Progress.refit(progress, SEVEN_QUESTS) do
			Upgrades.grant(data.upgrades, unlock)
		end
	end,
}

-- Why a save can't be used.
SaveShape.Reason = table.freeze({
	-- It was saved by a newer version of the game than this server runs.
	TooNew = "TooNew",
	Broken = "Broken",
})

-- A new player's.
function SaveShape.blank(): Data
	return {
		version = SaveShape.VERSION,
		wallet = Wallet.new(),
		progress = Progress.new(),
		upgrades = Upgrades.new(),
		codex = Codex.new(),
		factory = {},
		blueprints = {},
		settings = Volumes.new() :: any,
		offlineRate = 0,
		seenAt = 0,
		stamp = "",
		vault = Vault.new(),
		remembered = Remembered.new(),
	}
end

-- A copy of something saveable.
function SaveShape.copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, item in value do
		result[key] = SaveShape.copy(item)
	end
	return result
end

-- Adds what is missing. Lists are left alone.
local function fill(target: any, from: any)
	for key, value in from do
		if type(key) ~= "string" then
			continue
		elseif target[key] == nil then
			target[key] = SaveShape.copy(value)
		elseif type(value) == "table" then
			fill(target[key], value)
		end
	end
end

-- Brings levels of upgrades that have since changed back to ones there are.
local function fixUpgrades(levels: Upgrades.Levels)
	for id, level in table.clone(levels) do
		local track = Tracks[id]
		levels[id] = if track then math.clamp(level, 1, #track) else nil :: any
	end
end

-- Turns what was saved into a player's data, without changing it. Nothing at all is a new player. Returns nil and a
-- Reason if it can't be used. The tests pass their own version and migrations.
function SaveShape.read(saved: any, version: number?, migrations: { Migration }?): (Data?, string?)
	if next(saved) == nil then
		return SaveShape.blank(), nil
	end
	local latest = version or SaveShape.VERSION
	local from = saved.version
	if type(from) ~= "number" then
		return nil, SaveShape.Reason.Broken
	elseif from > latest then
		return nil, SaveShape.Reason.TooNew
	end
	local data = SaveShape.copy(saved)
	local ok = pcall(function()
		for number = from, latest - 1 do
			(migrations or MIGRATIONS)[number](data)
			data.version = number + 1
		end
		fill(data, SaveShape.blank())
		fixUpgrades(data.upgrades)
	end)
	if not ok then
		return nil, SaveShape.Reason.Broken
	end
	return data, nil
end

return SaveShape
