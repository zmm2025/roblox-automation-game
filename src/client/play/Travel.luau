--!strict
-- Riding straight to another of the player's floors, up to the Top Level, or home to their own mine: from the rail, the
-- event chip, or the buttons over a lift pad. The server moves the character and plays the same short ride as the lift
-- pad.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cues = require("./Cues")
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Travel = {}

-- The Top Level, as a floor.
Travel.RIM = 0
-- Home: the floor of their own plot that the player last stood on. The server works out which. See LiftService.
Travel.HOME = -1
-- Not twice in a row by accident.
local WAIT_SECONDS = 1

local lastAt = -math.huge
-- Told how to get back from the Top Level, once.
local toldHome = false

local function rootPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	return if root then root.Position else nil
end

-- Whether the player is up on the Top Level.
function Travel.onRim(): boolean
	local position = rootPosition()
	return position ~= nil and position.Y > WorldConfig.RIM_Y - 6
end

-- Whether the player is away from their own plot: up on the Top Level, on a public ledge, on someone else's plot, or
-- down the shaft.
function Travel.isAway(): boolean
	local position = rootPosition()
	local own = SimClient.localPlot()
	if position == nil or own == nil then
		return false
	end
	local plotIndex = WorldConfig.locate(position)
	return plotIndex ~= own or Travel.onRim()
end

-- Rides to a floor of the player's own plot, to the Top Level with Travel.RIM, or home with Travel.HOME. `toStage` is
-- for the event stage on the Top Level.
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
		if floor == Travel.RIM and not toldHome then
			toldHome = true
			task.delay(1.5, function()
				Store.toast(Strings.travel.rimArrived, "info", "travel")
			end)
		end
	end
end

-- Rides home to the player's own mine, saying so.
function Travel.home()
	Store.toast(Strings.travel.goingHome, "info", "travel")
	Travel.go(Travel.HOME)
end

return Travel
