--!strict
-- The Star Beacons on the Top Level, one over the plot of each player who has finished the last layer, drawn from the
-- BeaconTier attribute on each plot's model. Each is stacked from its three models (see BeaconStack), tinted with its
-- tier's colour, with its star turning and its shards bobbing.
--
-- They are drawn whole while the camera is up on the Top Level. From floor 1, under the Top Level's deck, only the
-- crown and one stretched segment are drawn, as the base is out of sight, and that segment with its windows matte, as
-- glowing they would stretch into a beam of light; and from deeper down, nothing.
--
-- Glow is an accent: the star, the trim and the windows, which are dimmer than other Neon as they are wide. The light
-- only reaches the star and the top of the tower, so that the tower keeps its colours.
--
-- When a Beacon lights or grows, it rises out of its base a segment at a time and its star ignites. Other players'
-- Beacons do that by themselves. The player's own waits for the finale or the Recore to show it (see Finale), and
-- shows it anyway if they don't within a while.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Comfort = require("../state/Comfort")
local BeaconStack = require(ReplicatedStorage.Shared.BeaconStack)
local Colors = require(script.Parent.Parent.factory.Colors)
local Pieces = require(script.Parent.Parent.factory.Pieces)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local StarBeacon = require(ReplicatedStorage.Shared.content.StarBeacon)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local FrameProbe = require("../FrameProbe")

local StarBeacons = {}

local ART = Visuals.beacon
local CHECK_SECONDS = 0.25
-- How long another player's Beacon takes to rise, and how long the player's own waits to be shown.
local OTHERS_SECONDS = 3
local PENDING_SECONDS = 30
-- When it first appears: how long the base takes to come up out of the deck, and the crown to drop onto it, and from
-- how high.
local BASE_SECONDS = 0.45
local CROWN_SECONDS = 0.4
local CROWN_DROP = 14
-- How long the flare of its ignition takes to die down.
local FLARE_SECONDS = 1.6
-- How bright the star and its glow are before it's lit, out of 1.
local UNLIT = 0.22
-- Further from the camera than this, they stand still.
local MOVE_STUDS = 700

type Form = "full" | "low" | "none"

-- One copy of a model's parts. A matte one has no Neon.
type Set = { parts: { BasePart }, pieces: { Pieces.Piece }, parented: boolean, matte: boolean }

-- What happens as one grows. Each is called once.
export type Hooks = {
	-- A segment landed, or the base or crown did; `count` of them are up.
	landed: ((count: number, at: Vector3) -> ())?,
	-- Its star lit.
	lit: ((at: Vector3) -> ())?,
}

type Growth = {
	fromTier: number,
	startedAt: number,
	seconds: number,
	hooks: Hooks,
	landed: number,
	done: boolean,
}

type Beacon = {
	plotIndex: number,
	ground: CFrame,
	-- The tier shown, or the one it's growing to. 0 when there's none.
	tier: number,
	plan: BeaconStack.Plan,
	-- What its base and segments are scaled by upwards, its crown, and every piece across.
	scale: number,
	crownScale: number,
	across: number,
	color: Color3,
	-- Its tint cycles through every hue.
	rainbow: boolean,
	risen: number,
	-- How far the base is up out of the deck, and how far the crown is above where it rests, while it appears.
	baseUp: number,
	crownDrop: number,
	-- How lit the star is, from 0 to 1, and the flare on top of that.
	lit: number,
	flare: number,
	base: Set?,
	crown: Set?,
	segments: { Set },
	light: PointLight?,
	sparkles: ParticleEmitter?,
	form: Form,
	growth: Growth?,
	angle: number,
	-- Needs placing again.
	dirty: boolean,
}

local folder: Folder? = nil
local beacons: { [number]: Beacon } = {}
-- The player's own Beacon's change, until the finale or the Recore shows it.
local pending: { [number]: { from: number, to: number, at: number } } = {}
local form: Form = "none"

local function parentOf(): Folder
	if folder == nil then
		local made = Instance.new("Folder")
		made.Name = "StarBeacons"
		made.Parent = workspace
		folder = made
	end
	return folder :: Folder
end

local function plotModel(plotIndex: number): Instance?
	local world = workspace:FindFirstChild("World")
	local plots = world and world:FindFirstChild("Plots")
	return plots and plots:FindFirstChild(`Plot{plotIndex}`)
end

local function tierAttribute(plotIndex: number): number
	local model = plotModel(plotIndex)
	local tier: any = model and model:GetAttribute("BeaconTier")
	return if type(tier) == "number" then math.clamp(tier, 0, #StarBeacon) else 0
end

-- Where a plot's Beacon stands, on the Top Level's deck, facing the middle of the shaft.
function StarBeacons.groundOf(plotIndex: number): CFrame
	local x, y, z = WorldConfig.plotToWorldXYZ(plotIndex, WorldConfig.FLOOR_SIZE / 2, WorldConfig.RIM_Y, ART.backStuds)
	local at = Vector3.new(x, y, z)
	return CFrame.lookAt(at, Vector3.new(0, y, 0))
end

local function colorOf(tier: number): Color3
	return Colors.of(StarBeacon[math.clamp(tier, 1, #StarBeacon)].color)
end

local function isRainbow(tier: number): boolean
	return tier > 0 and StarBeacon[math.clamp(tier, 1, #StarBeacon)].rainbow == true
end

-- A rainbow tier's colour now, out of step from one plot to the next.
local function rainbowOf(plotIndex: number, clock: number): Color3
	local hue = (clock / ART.rainbowSeconds + plotIndex / WorldConfig.PLOT_COUNT) % 1
	return Color3.fromHSV(hue, ART.rainbowSaturation, 1)
end

local function tintOf(color: Color3): Color3
	local k = ART.tintBrightness
	return Color3.new(math.min(color.R * k, 1), math.min(color.G * k, 1), math.min(color.B * k, 1))
end

local function newSet(model: string): Set
	local pieces = Pieces.of(model)
	local parts: { BasePart } = {}
	for index, piece in pieces do
		local part = piece.part:Clone()
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		parts[index] = part
	end
	return { parts = parts, pieces = pieces, parented = false, matte = false }
end

-- The windows' colour: dim as Neon, as Neon blooms, and as modelled when matte.
local function windowOf(set: Set): Color3
	local brightness = if set.matte then 1 else ART.windowBrightness
	return Color3.new(brightness, brightness, brightness)
end

local function show(set: Set?, wanted: boolean, matte: boolean?)
	local isMatte = matte == true
	if set == nil then
		return
	end
	if set.matte ~= isMatte then
		set.matte = isMatte
		for index, part in set.parts do
			local piece = set.pieces[index]
			local material = piece.part.Material
			part.Material = if isMatte and material == Enum.Material.Neon then Enum.Material.SmoothPlastic else material
			if piece.role == "Glow" then
				part.Color = windowOf(set)
			end
		end
	end
	if set.parented == wanted then
		return
	end
	set.parented = wanted
	local parent = if wanted then parentOf() else nil
	for _, part in set.parts do
		part.Parent = parent
	end
end

-- Moves a set to stand at `at`, scaled by `stretch` in each direction.
local function place(set: Set, at: CFrame, stretch: Vector3, moved: { BasePart }, frames: { CFrame })
	for index, piece in set.pieces do
		local part = set.parts[index]
		local size = piece.size * stretch
		if part.Size ~= size then
			part.Size = size
		end
		table.insert(moved, part)
		table.insert(frames, at * (piece.offset.Rotation + piece.offset.Position * stretch))
	end
end

local function setsOf(beacon: Beacon): { Set }
	local list = { beacon.base, beacon.crown }
	for _, set in beacon.segments do
		table.insert(list, set)
	end
	return list :: { Set }
end

local function recolor(beacon: Beacon)
	local tint = tintOf(beacon.color)
	local star = Colors.of(ART.starColor)
	local level = UNLIT + (1 - UNLIT) * beacon.lit
	for _, set in setsOf(beacon) do
		local isCrown = set == beacon.crown
		for index, piece in set.pieces do
			local part = set.parts[index]
			if piece.role == "Tint" then
				part.Color = tint
			elseif isCrown and (piece.role == "Glow" or piece.role == "Spin") then
				local own = if piece.role == "Spin" then star else piece.part.Color
				local color = Colors.scale(own, level)
				part.Color = color:Lerp(Color3.new(1, 1, 1), math.clamp(beacon.flare, 0, 1) * 0.5)
			elseif piece.role == "Glow" then
				part.Color = windowOf(set)
			end
		end
	end
	local light = beacon.light
	if light then
		local tier = StarBeacon[math.max(beacon.tier, 1)]
		light.Color = star
		light.Range = ART.lightStuds + ART.lightStep * (math.max(beacon.tier, 1) - 1)
		light.Brightness = tier.brightness * (beacon.lit + 2.5 * beacon.flare)
	end
	local sparkles = beacon.sparkles
	if sparkles then
		sparkles.Color = ColorSequence.new(Color3.new(1, 1, 1), beacon.color)
		sparkles.Rate = ART.sparkles * beacon.lit
	end
end

local function crownPart(beacon: Beacon, role: string): BasePart?
	local crown = beacon.crown
	if crown == nil then
		return nil
	end
	for index, piece in crown.pieces do
		if piece.role == role then
			return crown.parts[index]
		end
	end
	return nil
end

local function build(plotIndex: number): Beacon
	local beacon: Beacon = {
		plotIndex = plotIndex,
		ground = StarBeacons.groundOf(plotIndex),
		tier = 0,
		plan = BeaconStack.plan(1),
		scale = 1,
		crownScale = 1,
		across = 1,
		color = colorOf(1),
		rainbow = false,
		risen = 0,
		baseUp = 1,
		crownDrop = 0,
		lit = 1,
		flare = 0,
		base = newSet(ART.base),
		crown = newSet(ART.crown),
		segments = {},
		light = nil,
		sparkles = nil,
		form = "none",
		growth = nil,
		angle = plotIndex,
		dirty = true,
	}
	local star = crownPart(beacon, "Spin")
	if star then
		local light = Instance.new("PointLight")
		light.Shadows = false
		light.Parent = star
		beacon.light = light
		local sparkles = Instance.new("ParticleEmitter")
		sparkles.LightEmission = 1
		sparkles.LightInfluence = 0
		sparkles.Size = NumberSequence.new(1.4, 0)
		sparkles.Lifetime = NumberRange.new(1.5, 3)
		sparkles.Speed = NumberRange.new(6, 16)
		sparkles.SpreadAngle = Vector2.new(180, 180)
		sparkles.Parent = star
		beacon.sparkles = sparkles
	end
	return beacon
end

local function segmentAt(beacon: Beacon, index: number): Set
	local set = beacon.segments[index]
	if set == nil then
		set = newSet(ART.segment)
		beacon.segments[index] = set
		recolor(beacon)
	end
	return set
end

-- Puts every part where it goes now. Only the star and the shards move after that.
local function layout(beacon: Beacon)
	beacon.dirty = false
	local moved, frames = {}, {}
	local wanted = if beacon.tier > 0 then beacon.form else "none"
	local scale, across = beacon.scale, beacon.across
	local ground = beacon.ground
	local baseY = ART.baseStuds * scale
	local crownY = BeaconStack.crownY(beacon.plan, beacon.risen) + beacon.crownDrop
	local used = 0
	if wanted == "full" then
		show(beacon.base, true)
		place(
			beacon.base :: Set,
			ground * CFrame.new(0, (beacon.baseUp - 1) * baseY, 0),
			Vector3.new(across, scale, across),
			moved,
			frames
		)
		for _, piece in BeaconStack.pieces(beacon.plan, beacon.risen) do
			if piece.part == "segment" then
				used += 1
				local set = segmentAt(beacon, used)
				show(set, true)
				place(
					set,
					ground * CFrame.new(0, piece.y, 0),
					Vector3.new(across, scale * piece.grown, across),
					moved,
					frames
				)
			end
		end
	elseif wanted == "low" then
		show(beacon.base, false)
		if beacon.risen > 0 then
			used = 1
			local set = segmentAt(beacon, 1)
			show(set, true, true)
			place(
				set,
				ground * CFrame.new(0, baseY, 0),
				Vector3.new(across, scale * beacon.risen, across),
				moved,
				frames
			)
		end
	else
		show(beacon.base, false)
	end
	for index, set in beacon.segments do
		if index > used then
			show(set, false)
		end
	end
	local hasCrown = wanted ~= "none"
	show(beacon.crown, hasCrown)
	if hasCrown then
		place(
			beacon.crown :: Set,
			ground * CFrame.new(0, crownY, 0),
			Vector3.new(across, beacon.crownScale, across),
			moved,
			frames
		)
	end
	local sparkles = beacon.sparkles
	if sparkles then
		local star = crownPart(beacon, "Spin")
		sparkles.Parent = if wanted == "full" then star else nil
	end
	if #moved > 0 then
		workspace:BulkMoveTo(moved, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Turns the star and bobs the shards, from where layout put them.
local function animate(beacon: Beacon, clock: number, moved: { BasePart }, frames: { CFrame })
	local crown = beacon.crown
	if crown == nil or not crown.parented then
		return
	end
	local stretch = Vector3.new(beacon.across, beacon.crownScale, beacon.across)
	local at = beacon.ground * CFrame.new(0, BeaconStack.crownY(beacon.plan, beacon.risen) + beacon.crownDrop, 0)
	local still = Comfort.still()
	for index, piece in crown.pieces do
		local part = crown.parts[index]
		local rest = at * (piece.offset.Rotation + piece.offset.Position * stretch)
		if piece.role == "Spin" then
			local spindle = rest * CFrame.new(piece.part.PivotOffset.Position * stretch)
			local turn = if still then 0 else beacon.angle
			table.insert(moved, part)
			table.insert(frames, spindle * CFrame.Angles(0, turn, 0) * spindle:Inverse() * rest)
		elseif piece.role == "Bob" then
			local low: any, high: any = piece.part:GetAttribute("BobMin"), piece.part:GetAttribute("BobMax")
			local wave = if still then 0 else math.sin(clock * 2 * math.pi / ART.bobSeconds + beacon.plotIndex)
			local studs = ((low or 0) + (high or 0)) / 2 + ((high or 0) - (low or 0)) / 2 * wave
			table.insert(moved, part)
			table.insert(frames, rest + rest.UpVector * studs * beacon.crownScale)
		end
	end
end

local function setTier(beacon: Beacon, tier: number)
	beacon.tier = tier
	if tier > 0 then
		beacon.plan = BeaconStack.plan(tier)
		beacon.scale, beacon.crownScale, beacon.across = beacon.plan.scale, beacon.plan.crownScale, beacon.plan.across
		beacon.risen = beacon.plan.segments
		beacon.color = colorOf(tier)
	end
	beacon.rainbow = isRainbow(tier)
	beacon.baseUp, beacon.crownDrop = 1, 0
	beacon.lit, beacon.flare = 1, 0
	beacon.growth = nil
	beacon.dirty = true
	recolor(beacon)
end

local function beaconOf(plotIndex: number): Beacon
	local beacon = beacons[plotIndex]
	if beacon == nil then
		beacon = build(plotIndex)
		beacons[plotIndex] = beacon
		beacon.form = form
	end
	return beacon :: Beacon
end

-- Shows a plot's Beacon at a tier, at once.
local function snap(plotIndex: number, tier: number)
	if tier <= 0 and beacons[plotIndex] == nil then
		return
	end
	setTier(beaconOf(plotIndex), tier)
end

-- Where the star is, or will be once it has grown.
function StarBeacons.starAt(plotIndex: number, tier: number?): Vector3
	local level = tier or math.max(tierAttribute(plotIndex), 1)
	local plan = BeaconStack.plan(level)
	return StarBeacons.groundOf(plotIndex) * Vector3.new(0, plan.height - ART.crownStuds * plan.crownScale * 0.38, 0)
end

-- Grows a plot's Beacon from one tier to another over some seconds, from nothing when `fromTier` is 0: its base comes
-- up, its crown drops on, and its segments rise one at a time before its star lights.
function StarBeacons.grow(plotIndex: number, fromTier: number, toTier: number, seconds: number, hooks: Hooks?)
	local beacon = beaconOf(plotIndex)
	setTier(beacon, math.max(fromTier, 0))
	if fromTier <= 0 then
		beacon.plan = BeaconStack.plan(toTier)
		beacon.scale, beacon.crownScale, beacon.across = beacon.plan.scale, beacon.plan.crownScale, beacon.plan.across
		beacon.color = colorOf(toTier)
		beacon.risen = 0
		beacon.baseUp = 0
		beacon.crownDrop = CROWN_DROP
		beacon.lit = 0
	end
	beacon.tier = toTier
	beacon.rainbow = false
	beacon.growth = {
		fromTier = fromTier,
		startedAt = os.clock(),
		seconds = math.max(seconds, 0.1),
		hooks = hooks or {},
		landed = 0,
		done = false,
	}
	beacon.dirty = true
	recolor(beacon)
end

-- Ends a plot's growing at once, with its star lit.
function StarBeacons.finish(plotIndex: number)
	local beacon = beacons[plotIndex]
	local growth = beacon and beacon.growth
	if beacon and growth then
		growth.startedAt = os.clock() - growth.seconds
	end
end

-- Lights a plot's star again, as bright as when it first lit, when the finale is played once more.
function StarBeacons.flare(plotIndex: number)
	local beacon = beacons[plotIndex]
	if beacon == nil or beacon.tier <= 0 then
		return
	end
	beacon.flare = 1
	local sparkles = beacon.sparkles
	if sparkles and sparkles.Parent then
		sparkles:Emit(60)
	end
	recolor(beacon)
end

function StarBeacons.isGrowing(plotIndex: number): boolean
	local beacon = beacons[plotIndex]
	return beacon ~= nil and beacon.growth ~= nil
end

local function step(beacon: Beacon, clock: number)
	local growth = beacon.growth :: Growth
	local t = math.clamp((clock - growth.startedAt) / growth.seconds, 0, 1)
	local target = BeaconStack.plan(beacon.tier)
	local fromSegments = 0
	local rise = t
	if growth.fromTier <= 0 then
		-- The base and the crown first, then the segments.
		local appear = (BASE_SECONDS + CROWN_SECONDS) / growth.seconds
		local baseT = math.clamp(t * growth.seconds / BASE_SECONDS, 0, 1)
		local crownT = math.clamp((t * growth.seconds - BASE_SECONDS) / CROWN_SECONDS, 0, 1)
		beacon.baseUp = 1 - (1 - baseT) ^ 2
		beacon.crownDrop = CROWN_DROP * (1 - crownT * crownT)
		if growth.landed == 0 and baseT >= 1 then
			growth.landed = -1
			if growth.hooks.landed then
				growth.hooks.landed(0, beacon.ground.Position)
			end
		end
		if growth.landed == -1 and crownT >= 1 then
			growth.landed = 0
			if growth.hooks.landed then
				growth.hooks.landed(0, beacon.ground * Vector3.new(0, ART.baseStuds * target.scale, 0))
			end
		end
		rise = math.clamp((t - appear) / (1 - appear), 0, 1)
	else
		local before = BeaconStack.plan(growth.fromTier)
		fromSegments = before.segments
		beacon.scale = before.scale + (target.scale - before.scale) * t
		beacon.crownScale = before.crownScale + (target.crownScale - before.crownScale) * t
		beacon.across = before.across + (target.across - before.across) * t
		beacon.color = colorOf(growth.fromTier):Lerp(colorOf(beacon.tier), t)
	end
	beacon.plan = {
		tier = target.tier,
		segments = target.segments,
		scale = beacon.scale,
		crownScale = beacon.crownScale,
		across = beacon.across,
		height = target.height,
		width = target.width,
	}
	beacon.risen = BeaconStack.risen(target, fromSegments, rise)
	local landed = BeaconStack.landed(target, fromSegments, rise)
	if growth.landed >= 0 and landed > math.max(growth.landed, fromSegments) and rise > 0 then
		growth.landed = landed
		if growth.hooks.landed then
			growth.hooks.landed(landed, beacon.ground * Vector3.new(0, ART.baseStuds * beacon.scale, 0))
		end
	end
	if t >= 1 then
		beacon.growth = nil
		beacon.scale, beacon.crownScale, beacon.across = target.scale, target.crownScale, target.across
		beacon.plan = target
		beacon.color = colorOf(beacon.tier)
		beacon.rainbow = isRainbow(beacon.tier)
		beacon.baseUp, beacon.crownDrop = 1, 0
		if beacon.lit < 1 or growth.fromTier > 0 then
			beacon.lit = 1
			beacon.flare = 1
			local sparkles = beacon.sparkles
			if sparkles and sparkles.Parent then
				sparkles:Emit(60)
			end
		end
		if growth.hooks.lit then
			growth.hooks.lit(StarBeacons.starAt(beacon.plotIndex, beacon.tier))
		end
	end
	beacon.dirty = true
	recolor(beacon)
end

-- What the camera can see of them.
local function formFor(position: Vector3): Form
	if position.Y >= WorldConfig.RIM_Y - 2 then
		return "full"
	elseif WorldConfig.layerOfY(position.Y) == 1 then
		return "low"
	end
	return "none"
end

local function frame(dt: number)
	local clock = os.clock()
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	local moved, frames = {}, {}
	for plotIndex, beacon in beacons do
		if beacon.growth then
			-- Always whole while it grows, as that is worth looking at.
			if beacon.form ~= "full" then
				beacon.form = "full"
				beacon.dirty = true
			end
			step(beacon, clock)
		elseif beacon.form ~= form then
			beacon.form = form
			beacon.dirty = true
		end
		if beacon.rainbow then
			beacon.color = rainbowOf(plotIndex, clock)
			recolor(beacon)
		end
		if beacon.flare > 0 then
			beacon.flare = math.max(beacon.flare - dt / FLARE_SECONDS, 0)
			recolor(beacon)
		end
		if beacon.dirty then
			layout(beacon)
		end
		if beacon.tier > 0 and (beacon.ground.Position - eye).Magnitude < MOVE_STUDS then
			beacon.angle = (beacon.angle + ART.starSpin * dt) % (2 * math.pi)
			animate(beacon, clock, moved, frames)
		end
		local waiting = pending[plotIndex]
		if waiting and clock - waiting.at > PENDING_SECONDS then
			pending[plotIndex] = nil
			snap(plotIndex, tierAttribute(plotIndex))
		end
	end
	if #moved > 0 then
		workspace:BulkMoveTo(moved, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- The player's own Beacon's change that hasn't been shown yet, if there is one: the tiers from and to.
function StarBeacons.takePending(plotIndex: number): (number?, number?)
	local waiting = pending[plotIndex]
	if waiting == nil then
		return nil, nil
	end
	pending[plotIndex] = nil
	return waiting.from, waiting.to
end

-- Someone's Beacon lit or grew.
function StarBeacons.hear(message: any)
	local plotIndex = message.plot
	if plotIndex == SimClient.localPlot() then
		pending[plotIndex] = { from = message.from, to = message.tier, at = os.clock() }
		snap(plotIndex, message.from)
		return
	end
	StarBeacons.grow(plotIndex, message.from, message.tier, OTHERS_SECONDS)
end

local function tierChanged(plotIndex: number)
	local tier = tierAttribute(plotIndex)
	local waiting = pending[plotIndex]
	local beacon = beacons[plotIndex]
	if waiting and waiting.to == tier then
		return
	elseif beacon and beacon.growth and beacon.tier == tier then
		return
	end
	pending[plotIndex] = nil
	snap(plotIndex, tier)
end

function StarBeacons.start()
	task.spawn(function()
		local plots = workspace:WaitForChild("World"):WaitForChild("Plots")
		for plotIndex = 1, WorldConfig.PLOT_COUNT do
			local model = plots:WaitForChild(`Plot{plotIndex}`)
			model:GetAttributeChangedSignal("BeaconTier"):Connect(function()
				tierChanged(plotIndex)
			end)
			tierChanged(plotIndex)
		end
	end)
	local elapsed = CHECK_SECONDS
	RunService.Heartbeat:Connect(FrameProbe.wrap("world.StarBeacons", function(dt)
		elapsed += dt
		local camera = workspace.CurrentCamera
		if elapsed >= CHECK_SECONDS and camera then
			elapsed = 0
			form = formFor(camera.CFrame.Position)
		end
		frame(dt)
	end))
end

-- What is drawn, for tests: each Beacon's tier, how many segments are up, how high its star is above its base, how wide
-- it is, and how many parts it has out.
function StarBeacons.state(): any
	local list = {}
	for plotIndex, beacon in beacons do
		local parts = 0
		for _, set in setsOf(beacon) do
			if set.parented then
				parts += #set.parts
			end
		end
		local star = crownPart(beacon, "Spin")
		list[tostring(plotIndex)] = {
			tier = beacon.tier,
			risen = beacon.risen,
			form = beacon.form,
			growing = beacon.growth ~= nil,
			parts = parts,
			-- How high its star stands, when it's drawn, and how high it will once it has grown.
			drawnHeight = if star and star.Parent then math.round(star.Position.Y - beacon.ground.Y) else 0,
			height = if beacon.tier > 0
				then math.round(StarBeacons.starAt(plotIndex, beacon.tier).Y - beacon.ground.Y)
				else 0,
			-- How wide its segments are drawn.
			width = math.round(beacon.across * ART.segmentWidthStuds),
		}
	end
	return list
end

return StarBeacons
