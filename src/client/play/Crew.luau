--!strict
-- The others hitting the Giant Geode with the player, so it reads as something done together. Each one who hits it
-- glows in the Geode's pink for a moment, a burst of pink flies off the rock on their side, and a "+1" rises over them.
-- The player's own hits have their own effects, in Pickaxe.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Colors = require(script.Parent.Parent.factory.Colors)
local Effects = require(script.Parent.Parent.factory.Effects)
local Popups = require("./Popups")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local FrameProbe = require("../FrameProbe")

export type Hitter = { user: number, x: number, y: number, z: number }

local Crew = {}

-- How long someone glows after their last hit, and how far from where the server says they stood a character may be.
local GLOW_SECONDS = 2.5
local FIND_STUDS = 6
-- The most outlined at once: Roblox draws only so many.
local MOST_GLOWING = 6

type Glowing = { outline: Highlight, ends: number }

local glowing: { [Model]: Glowing } = {}
local count = 0
local started = false

-- The character standing nearest a point, if one is near enough: another player's, or a stand-in's in a Studio test.
local function characterNear(at: Vector3): Model?
	local best, bestStuds = nil, FIND_STUDS
	local function consider(model: Instance?)
		if model == nil or not model:IsA("Model") or model == Players.LocalPlayer.Character then
			return
		end
		local root = model:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local studs = (root.Position - at).Magnitude
			if studs < bestStuds then
				best, bestStuds = model, studs
			end
		end
	end
	for _, player in Players:GetPlayers() do
		consider(player.Character)
	end
	for _, child in workspace:GetChildren() do
		if child:FindFirstChildOfClass("Humanoid") then
			consider(child)
		end
	end
	return best
end

local function glow(character: Model, color: Color3)
	local now = os.clock()
	local one = glowing[character]
	if one == nil then
		if count >= MOST_GLOWING then
			return
		end
		local outline = Instance.new("Highlight")
		outline.Name = "CrewGlow"
		outline.FillColor = color
		outline.FillTransparency = 0.75
		outline.OutlineColor = color
		outline.OutlineTransparency = 0
		outline.DepthMode = Enum.HighlightDepthMode.Occluded
		outline.Adornee = character
		outline.Parent = character
		one = { outline = outline, ends = now }
		glowing[character] = one
		count += 1
	end
	(one :: Glowing).ends = now + GLOW_SECONDS
end

local function frame()
	local now = os.clock()
	for character, one in glowing do
		local left = one.ends - now
		if left <= 0 or character.Parent == nil then
			one.outline:Destroy()
			glowing[character] = nil
			count -= 1
		elseif left < 0.5 then
			-- Fades out over its last half second.
			one.outline.OutlineTransparency = 1 - left / 0.5
			one.outline.FillTransparency = 0.75 + 0.25 * (1 - left / 0.5)
		else
			one.outline.OutlineTransparency = 0
			one.outline.FillTransparency = 0.75
		end
	end
end

-- Others' hits on the Giant Geode, whose middle is `centre` and which is `size` studs across.
function Crew.hits(hitters: { Hitter }, centre: Vector3, size: number)
	if not started then
		started = true
		RunService.Heartbeat:Connect(FrameProbe.wrap("play.Crew", frame))
	end
	local color = Colors.glow(Visuals.events.giantGeode)
	for _, hitter in hitters do
		if hitter.user ~= Players.LocalPlayer.UserId then
			local at = Vector3.new(hitter.x, hitter.y, hitter.z)
			local character = characterNear(at)
			local stand = if character then character:GetPivot().Position else at
			if character then
				glow(character, color)
			end
			local flat = Vector3.new(stand.X - centre.X, 0, stand.Z - centre.Z)
			local side = if flat.Magnitude > 0 then flat.Unit else Vector3.xAxis
			Effects.burst(centre + side * size * 0.45, color, 10, true)
			Popups.show(stand + Vector3.yAxis * 3.5, Strings.events.crewHit, color)
		end
	end
end

-- Who is glowing, for tests.
function Crew.state(): any
	local names = {}
	for character in glowing do
		table.insert(names, character.Name)
	end
	return { glowing = names }
end

return Crew
