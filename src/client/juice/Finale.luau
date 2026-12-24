--!strict
-- The two moments past layer 4: the finale, when the player's Star Beacon lights on the Top Level, and each Recore.
--
-- The first finale is the biggest thing in the game, about eleven seconds long: the Core Drill surges, the camera rises
-- up the shaft to the Top Level, the Beacon comes up out of its base a segment at a time, and its star ignites with a
-- shockwave and a burst of every gem colour. Then the camera comes back and the Sparks it gave count up, with the way to
-- Recore again. A Recore plays a shorter one: the Core Drill's crown grows, and the Beacon grows one segment and takes
-- its new colour. Playing the finale again with nothing new to show just lights the star once more.
--
-- All of them can be skipped after two seconds, and whatever happens the player gets their camera and controls back.
-- With reduced motion the camera stays with the player and everything happens at once.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Comfort = require("../state/Comfort")
local Content = require(ReplicatedStorage.Shared.content.Content)
local CoreGlow = require(script.Parent.CoreGlow)
local CoreTier = require(script.Parent.Parent.world.CoreTier)
local Cues = require("../play/Cues")
local Effects = require(script.Parent.Parent.factory.Effects)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Layout = require(script.Parent.Parent.factory.Layout)
local RecoreShow = require(script.Parent.RecoreShow)
local SceneClock = require(script.Parent.SceneClock)
local ScenePads = require(script.Parent.ScenePads)
local ShaftPath = require(script.Parent.ShaftPath)
local Shake = require(script.Parent.Shake)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local StarBeacon = require(ReplicatedStorage.Shared.content.StarBeacon)
local StarBeacons = require(script.Parent.Parent.world.StarBeacons)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local Wording = require("../ui/Wording")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Finale = {}

-- The full finale's parts, in seconds: the Core surging, the rise up the shaft, the Beacon assembling, the star lit and
-- held on, and the way back.
local SURGE_SECONDS = 1.4
local RISE_SECONDS = 2.6
local ASSEMBLE_SECONDS = 3.4
local HOLD_SECONDS = 2.2
local RETURN_SECONDS = 1.8
-- The shorter one's.
local SHORT_RISE_SECONDS = 1.6
local SHORT_GROW_SECONDS = 1.6
local SHORT_HOLD_SECONDS = 1.4
local CORE_SECONDS = 1.4
local SHORT_RETURN_SECONDS = 1.3
-- When it can be skipped, and how quickly it comes back when it is.
local SKIP_AFTER = 2
local SKIP_RETURN_SECONDS = 0.5
-- How long to wait for the server to say what changed at a Recore.
local RECORE_WAIT = 1.2
-- How long the card with the reward stays up.
local REWARD_SECONDS = 9
local COINS = 40
-- Where the camera is on the Top Level: this far in towards the shaft's middle from the Beacon, which keeps it on the
-- Beacon's side of the Core's crown, this far to one side, and this high, looking up at the whole Beacon with this much
-- room over its star. It widens its view, up to the most, for a tall one.
local EYE_IN = Visuals.beacon.eyeIn
local EYE_SIDE = Visuals.beacon.eyeSide
local EYE_UP = Visuals.beacon.eyeUp
local STAR_ROOM = 10
local SHOT_FIELD = { least = 70, most = 92, room = 1.15 }
-- Where it looks at the Core from: this far out over the shaft from its middle, and this high.
local CORE_OUT = 30
local CORE_UP = 12
local WIDE_FIELD_OF_VIEW = 82
local GEMS = { "gem_common", "gem_uncommon", "gem_rare", "gem_epic", "gem_legendary", "gem_mythic", "gem_secret" }
local SHOCKWAVE_SECONDS = 1.1

local isPlaying = false
-- Bursts of each gem's colour at the star, made once.
local bursts: { ParticleEmitter } = {}

local function smooth(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

local function rootOf(): BasePart?
	local character = Players.LocalPlayer.Character
	return character and character.PrimaryPart
end

local function controls(): any
	local ok, module = pcall(function()
		local scripts = Players.LocalPlayer:WaitForChild("PlayerScripts", 2)
		local player = scripts and scripts:FindFirstChild("PlayerModule")
		return if player and player:IsA("ModuleScript") then (require :: any)(player):GetControls() else nil
	end)
	return if ok then module else nil
end

local function setControls(enabled: boolean)
	local found = controls()
	if found then
		pcall(function()
			if enabled then
				found:Enable()
			else
				found:Disable()
			end
		end)
	end
end

local function burstsAt(position: Vector3): { ParticleEmitter }
	if #bursts == 0 then
		local host = Instance.new("Attachment")
		host.Name = "FinaleBursts"
		host.Parent = workspace.Terrain
		for _, gem in GEMS do
			local color = Color3.fromHex(Visuals.items[gem].color)
			local emitter = Instance.new("ParticleEmitter")
			emitter.Enabled = false
			emitter.LightEmission = 1
			emitter.LightInfluence = 0
			emitter.Brightness = 2
			emitter.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.3), color)
			emitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 3.2),
				NumberSequenceKeypoint.new(0.7, 2),
				NumberSequenceKeypoint.new(1, 0),
			})
			emitter.Lifetime = NumberRange.new(1.2, 2.2)
			emitter.Speed = NumberRange.new(40, 90)
			emitter.SpreadAngle = Vector2.new(180, 180)
			emitter.Acceleration = Vector3.new(0, -30, 0)
			emitter.Drag = 1.5
			emitter.RotSpeed = NumberRange.new(-300, 300)
			emitter.Parent = host
			table.insert(bursts, emitter)
		end
	end
	local host = bursts[1].Parent :: Attachment
	host.WorldPosition = position
	return bursts
end

-- The star ignites: a shockwave, every gem's colour, and the biggest sound in the game.
local function ignite(at: Vector3, tier: number, big: boolean)
	local color = Color3.fromHex(StarBeacon[math.clamp(tier, 1, #StarBeacon)].color)
	Cues.play("Finale")
	Shake.add(if big then 1.1 else 0.6)
	Effects.ring(at, Color3.new(1, 1, 1), if big then 220 else 140, SHOCKWAVE_SECONDS, true)
	task.delay(0.12, Effects.ring, at, color, if big then 160 else 100, SHOCKWAVE_SECONDS, true)
	for _, emitter in burstsAt(at) do
		emitter:Emit(if big then 40 else 18)
	end
end

-- Where the camera looks at a Beacon from, aimed halfway between its foot and over its star, and how wide it sees.
local function beaconShot(plotIndex: number, tier: number): (CFrame, number)
	local ground = StarBeacons.groundOf(plotIndex)
	local star = StarBeacons.starAt(plotIndex, tier)
	local top = math.max(star.Y - ground.Y, 30) + STAR_ROOM
	local across = math.sqrt(EYE_SIDE * EYE_SIDE + EYE_IN * EYE_IN)
	local low, high = math.atan(-EYE_UP / across), math.atan((top - EYE_UP) / across)
	local aim = EYE_UP + across * math.tan((low + high) / 2)
	local eye = ground * Vector3.new(EYE_SIDE, EYE_UP, -EYE_IN)
	local field = math.clamp(math.deg(high - low) * SHOT_FIELD.room, SHOT_FIELD.least, SHOT_FIELD.most)
	return CFrame.lookAt(eye, ground * Vector3.new(0, aim, 0)), field
end

-- The field of view on the way to a shot that sees `field`: widening in the middle of the move.
local function widening(fieldBefore: number, field: number, t: number): number
	local base = fieldBefore + (field - fieldBefore) * smooth(t)
	return base + math.max(WIDE_FIELD_OF_VIEW - base, 0) * math.sin(math.pi * t)
end

-- Where the camera looks at the Core from, over the shaft, on a floor or the Top Level's crown.
local function coreShot(middle: Vector3): CFrame
	local out = Vector3.new(-middle.X, 0, -middle.Z)
	out = if out.Magnitude > 0 then out.Unit else Vector3.zAxis
	local eye = middle + out * CORE_OUT + Vector3.yAxis * CORE_UP
	-- Turned a little, so that it isn't flat on.
	local side = out:Cross(Vector3.yAxis) * 10
	return CFrame.lookAt(eye + side, middle + Vector3.yAxis * 4)
end

local function coreMiddle(plotIndex: number, floor: number): Vector3
	local core = Content.core
	return WorldConfig.cellToWorld(plotIndex, floor, core.x + (core.width - 1) / 2, core.z + (core.depth - 1) / 2).Position
end

local function floorOfPlayer(): number
	local root = rootOf()
	return if root then WorldConfig.layerOfY(root.Position.Y) else 1
end

-- Where Lifts' tubes stand on a floor of a plot, in the plot's own space. A tube is on the lower of its Lift's floors.
local function tubesOf(plotIndex: number, floor: number): { ShaftPath.Tube }
	local tubes: { ShaftPath.Tube } = {}
	if floor < 1 or not SimClient.isSubscribed(plotIndex) then
		return tubes
	end
	SimClient.world():forEachBuilding(plotIndex, function(building)
		if Kinds.of[building.typeId] == "lift" and math.max(building.floor, Layout.liftFloor(building)) == floor then
			local cell = WorldConfig.CELL
			table.insert(tubes, { x = (building.x + 0.5) * cell, z = (building.z + 0.5) * cell })
		end
	end)
	return tubes
end

-- A camera's place as one end of a way by the shaft, in the space of the plot it is over: the one it is furthest into.
local function endOf(position: Vector3): ShaftPath.End
	local plotIndex, x, y, z = 1, 0, 0, math.huge
	for index = 1, WorldConfig.PLOT_COUNT do
		local atX, atY, atZ = WorldConfig.worldToPlotXYZ(index, position)
		if atZ < z then
			plotIndex, x, y, z = index, atX, atY, atZ
		end
	end
	return {
		point = { x = x, y = y, z = z },
		tubes = tubesOf(plotIndex, WorldConfig.floorOfY(position.Y)),
		place = function(point)
			local worldX, worldY, worldZ = WorldConfig.plotToWorldXYZ(plotIndex, point.x, point.y, point.z)
			return { x = worldX, y = worldY, z = worldZ }
		end,
	}
end

local function lookOf(frame: CFrame): ShaftPath.Look
	local look = frame.LookVector
	return { yaw = math.atan2(-look.X, -look.Z), pitch = math.asin(math.clamp(look.Y, -1, 1)) }
end

-- From one shot to another by way of the shaft (see ShaftPath): the camera for each `t` of the way through.
local function through(from: CFrame, to: CFrame): (t: number) -> CFrame
	local way = ShaftPath.way(endOf(from.Position), endOf(to.Position))
	return function(t)
		local eye = way(t)
		local look = ShaftPath.look(lookOf(from), lookOf(to), t)
		return CFrame.new(eye.x, eye.y, eye.z) * CFrame.Angles(0, look.yaw, 0) * CFrame.Angles(look.pitch, 0, 0)
	end
end

-- A sequence that the camera plays. Each step waits, calling back each frame with how far through it is, unless it has
-- been skipped, when it returns at once.
type Run = {
	-- How long it has gone on, in seconds.
	clock: () -> number,
	skipped: () -> boolean,
	over: (seconds: number, step: ((t: number) -> ())?) -> (),
}

local function newRun(): Run
	local clock = SceneClock.new()
	local function skipped(): boolean
		return Store.finaleSkipped()
	end
	local function over(seconds: number, step: ((t: number) -> ())?)
		local from = clock()
		while true do
			if skipped() then
				return
			end
			local t = math.min((clock() - from) / seconds, 1)
			if step then
				step(t)
			end
			local finale = Store.finale()
			if finale and not finale.canSkip and clock() >= SKIP_AFTER then
				Store.setFinale({ canSkip = true, lit = finale.lit, tier = finale.tier })
			end
			if t >= 1 then
				return
			end
			RunService.PreRender:Wait()
		end
	end
	return { clock = clock, skipped = skipped, over = over }
end

local function setLit(tier: number)
	local finale = Store.finale()
	Store.setFinale({ canSkip = if finale then finale.canSkip else false, lit = true, tier = tier })
end

-- What a sequence does, given the camera, a Run, and a shot to come back to.
type Story = (camera: Camera, run: Run) -> ()

-- Plays a sequence with the camera, putting the camera and the controls back however it ends.
local function cinematic(tier: number, returnSeconds: number, story: Story)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local typeBefore, fieldBefore = camera.CameraType, camera.FieldOfView
	local home = camera.CFrame
	local startRoot = rootOf()
	local stoodAt = if startRoot then startRoot.Position else nil
	local run = newRun()
	Store.setCinematic({ layer = 1, stage = "finale" })
	Store.setFinale({ canSkip = false, lit = false, tier = tier })
	setControls(false)
	ScenePads.hide()
	camera.CameraType = Enum.CameraType.Scriptable

	local ok, message: any = pcall(story, camera, run)

	-- Back to where the player is, down the shaft.
	local from = camera.CFrame
	local fieldFrom = camera.FieldOfView
	local seconds = if run.skipped() then SKIP_RETURN_SECONDS else returnSeconds
	local back = home
	local root = rootOf()
	if root and stoodAt then
		-- Where it was, moved along with them if they have been moved.
		back = home + (root.Position - stoodAt)
	end
	local returned = pcall(function()
		local way = through(from, back)
		local startedAt = run.clock()
		while true do
			local t = math.min((run.clock() - startedAt) / seconds, 1)
			camera.CFrame = way(t)
			camera.FieldOfView = fieldFrom + (fieldBefore - fieldFrom) * smooth(t)
			if t >= 1 then
				return
			end
			RunService.PreRender:Wait()
		end
	end)
	if not returned then
		camera.CFrame = back
	end
	ScenePads.show()
	Shake.setRumble(0)
	camera.FieldOfView = fieldBefore
	camera.CameraType = if typeBefore == Enum.CameraType.Scriptable then Enum.CameraType.Custom else typeBefore
	setControls(true)
	Store.setFinale(nil)
	Store.setCinematic(nil)
	if not ok then
		warn(message)
	end
end

-- The full finale, for a Beacon that has just lit: from nothing to `tier`.
local function full(plotIndex: number, tier: number)
	cinematic(tier, RETURN_SECONDS, function(camera, run)
		local floor = floorOfPlayer()
		local middle = coreMiddle(plotIndex, floor)
		local fieldBefore = camera.FieldOfView

		-- The Core surges.
		Cues.play("Rumble")
		local core = coreShot(middle)
		local surged = 0
		run.over(SURGE_SECONDS, function(t)
			Shake.setRumble(0.25 + 0.45 * t)
			camera.CFrame = core * CFrame.new(0, 0, 6 * (1 - smooth(t)))
			if t * 4 >= surged then
				surged += 1
				CoreGlow.surge(plotIndex, floor)
			end
		end)

		-- Up the shaft.
		Shake.setRumble(0)
		Shake.add(0.4)
		Cues.play("Ride")
		local rim, rimField = beaconShot(plotIndex, tier)
		local rise = through(core, rim)
		run.over(RISE_SECONDS, function(t)
			camera.CFrame = rise(t)
			camera.FieldOfView = widening(fieldBefore, rimField, t)
		end)
		camera.FieldOfView = rimField

		-- The Beacon comes up, a segment at a time, and its star lights.
		local lit = false
		local color = Color3.fromHex(StarBeacon[math.clamp(tier, 1, #StarBeacon)].color)
		StarBeacons.grow(plotIndex, 0, tier, ASSEMBLE_SECONDS, {
			landed = function(count, at)
				Cues.play("PowerUp", at)
				Effects.ring(at, color, 26 + 4 * count, 0.5, true)
				Shake.add(0.15)
			end,
			lit = function(at)
				lit = true
				setLit(tier)
				ignite(at, tier, true)
			end,
		})
		run.over(ASSEMBLE_SECONDS + 0.1, function(t)
			camera.CFrame = rim * CFrame.new(0, 0, -10 * smooth(t))
		end)
		if not lit then
			StarBeacons.finish(plotIndex)
		end

		-- Held on it while it shines.
		local held = rim * CFrame.new(0, 0, -10)
		run.over(HOLD_SECONDS, function(t)
			camera.CFrame = held * CFrame.new(0, 2 * smooth(t), -4 * smooth(t))
		end)
	end)
	-- When it was skipped before it finished.
	StarBeacons.finish(plotIndex)
end

-- The shorter one: the Core's crown grows if it has, and the Beacon grows from `from` to `to`, or lights again. With no
-- Beacon yet (`to` is 0, before the finale) it shows the Core alone.
local function short(plotIndex: number, from: number, to: number, withCore: boolean)
	local hasBeacon = to >= 1
	cinematic(to, SHORT_RETURN_SECONDS, function(camera, run)
		local start = camera.CFrame
		local fieldBefore = camera.FieldOfView
		local beacon, beaconField = beaconShot(plotIndex, math.max(to, 1))
		local last = start
		Cues.play("Ride")
		if withCore then
			-- Up to the Core's crown on the Top Level, which grows.
			local crown = CoreTier.crownAt(plotIndex)
			local shot = coreShot(crown)
			local rise = through(start, shot)
			run.over(SHORT_RISE_SECONDS, function(t)
				camera.CFrame = rise(t)
			end)
			if not run.skipped() then
				local at = CoreTier.reveal(plotIndex, CORE_SECONDS)
				if at then
					Cues.play("PowerSurge", at)
					Effects.ring(at, Color3.new(1, 1, 1), 40, 0.6, true)
					Shake.add(0.35)
				end
			end
			run.over(CORE_SECONDS, function(t)
				camera.CFrame = shot * CFrame.new(0, 0, -3 * smooth(t))
			end)
			last = camera.CFrame
			if not hasBeacon then
				run.over(SHORT_HOLD_SECONDS, function(t)
					camera.CFrame = last * CFrame.new(0, 1.5 * smooth(t), -2 * smooth(t))
				end)
				return
			end
			run.over(SHORT_RISE_SECONDS * 0.7, function(t)
				camera.CFrame = last:Lerp(beacon, smooth(t))
				camera.FieldOfView = fieldBefore + (beaconField - fieldBefore) * smooth(t)
			end)
		elseif not hasBeacon then
			return
		else
			local rise = through(start, beacon)
			run.over(SHORT_RISE_SECONDS, function(t)
				camera.CFrame = rise(t)
				camera.FieldOfView = widening(fieldBefore, beaconField, t)
			end)
		end
		camera.FieldOfView = beaconField

		-- Grows a segment and takes its new colour, or just lights again.
		if not run.skipped() then
			if to > from then
				local color = Color3.fromHex(StarBeacon[math.clamp(to, 1, #StarBeacon)].color)
				StarBeacons.grow(plotIndex, from, to, SHORT_GROW_SECONDS, {
					landed = function(_count, at)
						Cues.play("PowerUp", at)
						Effects.ring(at, color, 30, 0.5, true)
					end,
					lit = function(at)
						setLit(to)
						ignite(at, to, false)
					end,
				})
				run.over(SHORT_GROW_SECONDS + 0.1, function(t)
					camera.CFrame = beacon * CFrame.new(0, 0, -6 * smooth(t))
				end)
			else
				StarBeacons.flare(plotIndex)
				setLit(to)
				ignite(StarBeacons.starAt(plotIndex, to), to, false)
			end
		end
		local held = camera.CFrame
		run.over(SHORT_HOLD_SECONDS, function(t)
			camera.CFrame = held * CFrame.new(0, 0, -3 * smooth(t))
		end)
	end)
	if hasBeacon then
		StarBeacons.finish(plotIndex)
	end
	if withCore then
		CoreTier.reveal(plotIndex, 0.1)
	end
end

-- With reduced motion: no camera moves, and everything happens at once.
local function still(plotIndex: number, from: number?, to: number, withCore: boolean)
	if withCore then
		CoreTier.reveal(plotIndex, 0.1)
	end
	if to < 1 then
		return
	end
	if from and to > from then
		StarBeacons.grow(plotIndex, from, to, 0.1)
	else
		StarBeacons.flare(plotIndex)
	end
	Cues.play("Finale")
end

local function reward(sparks: number, tier: number)
	local camera = workspace.CurrentCamera
	if camera then
		Store.throwCoins(camera.ViewportSize * Vector2.new(0.5, 0.5), COINS)
	end
	Store.showFinaleReward(sparks, tier, REWARD_SECONDS)
end

-- The Star Core is lit. The server has said what the player's Beacon is now (see StarBeacons.takePending).
function Finale.play(sparks: number, beacon: number)
	Store.waitForOpening()
	local plotIndex = SimClient.localPlot()
	if isPlaying or plotIndex == nil then
		return
	end
	isPlaying = true
	local from, to = StarBeacons.takePending(plotIndex)
	local tier = to or math.max(beacon, 1)
	if Comfort.still() then
		still(plotIndex, from, tier, false)
	elseif from == 0 then
		full(plotIndex, tier)
	else
		short(plotIndex, from or tier, tier, false)
	end
	reward(sparks, tier)
	isPlaying = false
end

-- A Recore has just happened: the player is back on layer 1 with their Core Shards. The server says just after this
-- what the Core and the Beacon are now, and the shorter sequence shows them.
function Finale.recored(shards: number, recores: number)
	Cues.play("Recore")
	Shake.add(0.9)
	local plotIndex = SimClient.localPlot()
	task.delay(RECORE_WAIT, function()
		local grew = plotIndex ~= nil and CoreTier.isPending(plotIndex)
		local note = if grew then Strings.recore.doneGrew else Strings.recore.done
		local name = Wording.shards(shards)
		Store.celebrate(Text.fill(Strings.recore.count, { count = recores }), name, { "recore" }, note)
		task.delay(1, function()
			Store.toast(Strings.recore.blueprintsReady, "info", "copy")
		end)
		if plotIndex == nil or isPlaying then
			return
		end
		local from, to = StarBeacons.takePending(plotIndex)
		local plan = RecoreShow.plan(grew, from, to, Store.recore().beacon)
		if plan == nil then
			return
		end
		isPlaying = true
		local tier = if plan.beacon == "none" then 0 else plan.tier
		if Comfort.still() then
			still(plotIndex, from, tier, plan.core)
		else
			short(plotIndex, plan.from, tier, plan.core)
		end
		if to and from and to > from then
			Store.toast(Text.fill(Strings.finale.beaconRaised, { level = to }), "rare", "star_beacon")
		end
		if grew then
			Store.toast(Strings.recore.coreGrew, "success", "recore")
		end
		isPlaying = false
	end)
end

-- For tests in Studio: plays the finale as if the player's Star Beacon had just lit, or, for any other name, a Recore's
-- scene before there is a Beacon. Only the scene: nothing is given or changed.
function Finale.rehearse(name: string)
	local plotIndex = SimClient.localPlot()
	if isPlaying or plotIndex == nil then
		return
	end
	isPlaying = true
	if name == "finale" then
		full(plotIndex, 1)
	else
		short(plotIndex, 0, 0, true)
	end
	isPlaying = false
end

return Finale
