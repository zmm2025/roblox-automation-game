--!strict
-- Picks where players' saves are kept.

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local MemorySaves = require(script.Parent.MemorySaves)
local ProfileSaves = require(script.Parent.ProfileSaves)
local SaveTypes = require(script.Parent.SaveTypes)

-- The data stores. Studio has its own, so that testing can't touch players' saves. A new name starts everyone again.
local LIVE = "Players"
local STUDIO = "StudioPlayers"

local Saves = {}

-- Data stores if there are any, or else memory. Yields.
--
-- Outside Studio it's always data stores, even when they're down: playing on without a save would lose everything done.
function Saves.choose(): SaveTypes.Keeper
	-- A place that isn't published has none.
	if game.GameId == 0 then
		return MemorySaves.new()
	end
	local profileStore: any = require(ServerStorage.ServerPackages.ProfileStore)
	if not RunService:IsStudio() then
		return ProfileSaves.new(profileStore, LIVE)
	end
	-- It tries them, to see if Studio may use them.
	while profileStore.DataStoreState == "NotReady" do
		task.wait()
	end
	if profileStore.DataStoreState ~= "Access" then
		return MemorySaves.new()
	end
	return ProfileSaves.new(profileStore, STUDIO)
end

return Saves
