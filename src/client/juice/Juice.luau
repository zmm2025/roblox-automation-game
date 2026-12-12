--!strict
-- Starts everything that makes the game feel good: sounds, shakes, and effects for the big moments.

local Players = game:GetService("Players")

local Comfort = require("../state/Comfort")
local Ambience = require(script.Parent.Ambience)
local CoreGlow = require(script.Parent.CoreGlow)
local Cues = require("../play/Cues")
local Effects = require(script.Parent.Parent.factory.Effects)
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local MachineSound = require(script.Parent.MachineSound)
local Music = require(script.Parent.Music)
local Shake = require(script.Parent.Shake)
local SoundPlayer = require(script.Parent.SoundPlayer)
local Theme = require("../ui/Theme")

local Juice = {}

-- How much each cue shakes the camera.
local SHAKES: { [string]: number } = {
	Hit = 0.22,
	Crack = 0.3,
	Gem = 0.45,
	SellBag = 0.3,
	Upgrade = 0.4,
	QuestComplete = 0.4,
	Unlock = 0.3,
	Arrive = 0.8,
	VeinHit = 0.25,
	Overcharge = 0.5,
	RushWin = 0.4,
	MeteorLand = 0.35,
	GeodeCrack = 0.7,
}

local CONFETTI = { Theme.colors.gold, Color3.fromHex("#ff5fb8"), Color3.fromHex("#4de8ff"), Theme.colors.mint }
local WAVES = 3
local WAVE_SECONDS = 0.16

-- Sparks of every colour around the player. Less at a lower Visual FX level, and none at Minimal.
local function confetti(wanted: number)
	local size = wanted * Comfort.confetti()
	if size <= 0 then
		return
	end
	local character = Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	if root == nil then
		return
	end
	Effects.ring(root.Position - Vector3.yAxis * 2.6, Theme.colors.gold, 16 * size)
	for wave = 1, WAVES do
		task.delay((wave - 1) * WAVE_SECONDS, function()
			for index, color in CONFETTI do
				local angle = (index + wave * 0.5) / #CONFETTI * 2 * math.pi
				local aside = Vector3.new(math.cos(angle), 0, math.sin(angle)) * 4
				Effects.burst(root.Position + aside + Vector3.yAxis, color, (14 * size) // 1, true)
			end
		end)
	end
end

local function hear(name: string)
	local shake = SHAKES[name]
	if shake then
		Shake.add(shake)
	end
	if name == "QuestComplete" or name == "RushWin" then
		confetti(1)
	elseif name == "Bought" then
		confetti(0.6)
	elseif name == "Arrive" then
		confetti(1.6)
	elseif name == "GeodeCrack" then
		confetti(1.4)
	end
end

function Juice.start()
	Shake.start()
	SoundPlayer.start()
	MachineSound.start()
	Ambience.start()
	Music.start()
	CoreGlow.start()
	Cues.played:Connect(hear)
	FactoryView.cue:Connect(hear)
end

return Juice
