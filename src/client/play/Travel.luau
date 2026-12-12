--!strict
-- Riding straight to another of the player's floors, or up to the Top Rim, from the rail or the event chip. The server
-- moves the character and plays the same short ride as the lift pad.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cues = require("./Cues")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Travel = {}

-- The Top Rim, as a floor.
Travel.RIM = 0
-- Not twice in a row by accident.
local WAIT_SECONDS = 1

local lastAt = -math.huge

-- Whether the player is up on the Top Rim.
function Travel.onRim(): boolean
	local character = Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	return root ~= nil and root.Position.Y > WorldConfig.RIM_Y - 6
end

-- Rides to a floor of the player's own plot, or to the Rim with Travel.RIM. `toStage` is for the event stage there.
function Travel.go(floor: number, toStage: boolean?)
	local now = os.clock()
	if now - lastAt < WAIT_SECONDS then
		return
	end
	lastAt = now
	local remotes = ReplicatedStorage:FindFirstChild("WorldRemotes")
	local remote = remotes and remotes:FindFirstChild("TravelTo")
	if remote and remote:IsA("RemoteEvent") then
		Cues.play("Step")
		remote:FireServer(floor, toStage == true)
	end
end

return Travel
