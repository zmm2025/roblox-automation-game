--!strict
-- The two moments past layer 4: the finale, when the Star Beacon lights on the Top Rim, and each Recore. The finale is
-- the biggest thing in the game: the camera flies up to the Beacon while it bursts, then comes back to the player.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Cues = require("../play/Cues")
local Effects = require(script.Parent.Parent.factory.Effects)
local Shake = require(script.Parent.Shake)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../ui/Theme")

local Finale = {}

-- How long to wait for the server's Beacon, how long the camera takes to get there and back, and how long it stays.
local BEACON_WAIT = 4
local FLY_SECONDS = 1.6
local STAY_SECONDS = 3.2
-- Where the camera looks from: this far towards the middle of the shaft from the Beacon's star, and this far above
-- it, so that the rocks of the rim stay behind the Beacon.
local EYE_IN = 70
local EYE_UP = 30
-- The bursts of sparks around the star: how many waves, how far apart, and the colours.
local WAVES = 6
local WAVE_SECONDS = 0.35
local COLORS =
	{ Theme.colors.gold, Color3.fromHex("#ff5fb8"), Color3.fromHex("#4de8ff"), Theme.colors.mint, Theme.colors.white }
local COINS = 40

local isPlaying = false

-- The star on top of this player's Beacon, once the server has built it.
local function starOf(plotIndex: number): BasePart?
	local folder = workspace:WaitForChild("StarBeacons", BEACON_WAIT)
	local model = folder and folder:WaitForChild(`StarBeacon{plotIndex}`, BEACON_WAIT)
	local star = model and model:WaitForChild("Star", BEACON_WAIT)
	return if star and star:IsA("BasePart") then star else nil
end

local function burstAround(position: Vector3, size: number)
	for wave = 1, WAVES do
		task.delay((wave - 1) * WAVE_SECONDS, function()
			Effects.ring(position, COLORS[(wave - 1) % #COLORS + 1], 30 * size + wave * 8)
			for index, color in COLORS do
				local angle = (index + wave * 0.4) / #COLORS * 2 * math.pi
				local aside = Vector3.new(math.cos(angle), math.sin(angle * 2) * 0.5, math.sin(angle)) * 8 * size
				Effects.burst(position + aside, color, (24 * size) // 1, true)
			end
			Shake.add(0.35)
		end)
	end
end

local function fly(camera: Camera, to: CFrame, seconds: number)
	local tween = TweenService:Create(
		camera,
		TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		{ CFrame = to }
	)
	tween:Play()
	tween.Completed:Wait()
end

-- Shows the Beacon lighting up, then puts the camera back.
local function visit(star: BasePart)
	local camera = workspace.CurrentCamera
	if camera == nil or GuiService.ReducedMotionEnabled then
		burstAround(star.Position, 1)
		return
	end
	local home = camera.CFrame
	camera.CameraType = Enum.CameraType.Scriptable
	local inward = Vector3.new(-star.Position.X, 0, -star.Position.Z)
	inward = if inward.Magnitude > 0 then inward.Unit else Vector3.zAxis
	local eye = star.Position + inward * EYE_IN + Vector3.yAxis * EYE_UP
	fly(camera, CFrame.lookAt(eye, star.Position), FLY_SECONDS)
	burstAround(star.Position, 1.4)
	task.wait(STAY_SECONDS)
	fly(camera, home, FLY_SECONDS)
	camera.CameraType = Enum.CameraType.Custom
end

-- The Star Core is lit: the Beacon comes on for everyone, and the player gets their Sparks.
function Finale.play(sparks: number, beacon: number)
	if isPlaying then
		return
	end
	isPlaying = true
	Cues.play("Finale")
	Shake.add(1.2)
	local character = Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	if root then
		burstAround(root.Position + Vector3.yAxis * 4, 0.6)
	end
	local camera = workspace.CurrentCamera
	if camera then
		Store.throwCoins(camera.ViewportSize * Vector2.new(0.5, 0.5), COINS)
	end
	local plotIndex = SimClient.localPlot()
	local star = if plotIndex then starOf(plotIndex) else nil
	if star then
		visit(star)
	end
	local note = Text.fill(Strings.finale.sparkReward, { count = sparks })
	Store.celebrate(Strings.finale.title, Strings.finale.body, { "star_beacon" }, note)
	if beacon > 1 then
		Store.toast(Text.fill(Strings.finale.beaconRaised, { level = beacon }), "rare", "star_beacon")
	end
	task.delay(STAY_SECONDS, function()
		Store.toast(Strings.finale.recoreOffer, "info", "recore")
	end)
	isPlaying = false
end

-- A Recore has just happened: the player is back on layer 1 with their Core Shards.
function Finale.recored(shards: number, recores: number)
	Cues.play("Recore")
	Shake.add(0.9)
	local character = Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	if root then
		burstAround(root.Position, 0.7)
	end
	-- The server says what the Beacon is now just after this.
	local beaconBefore = Store.recore().beacon
	local name = Text.fill(Strings.recore.gain, { count = shards })
	Store.celebrate(Text.fill(Strings.recore.count, { count = recores }), name, { "recore" }, Strings.recore.done)
	task.delay(1, function()
		Store.toast(Strings.recore.blueprintsReady, "info", "copy")
	end)
	task.delay(2, function()
		local beacon = Store.recore().beacon
		if beaconBefore > 0 and beacon > beaconBefore then
			Store.toast(Text.fill(Strings.finale.beaconRaised, { level = beacon }), "rare", "star_beacon")
		end
	end)
end

return Finale
