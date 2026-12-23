--!strict
-- What the server's events bring to mine: meteors that fall on the player's floors and on the public ledges, and the
-- Giant Geode on the event stage on the Top Level with everyone's hits on one meter. Both break down a stage at a time
-- as they're mined. Only the ones this player can hit are drawn; another plot's meteors are its owner's. Parts are
-- reused, and there are never more than a few dozen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Colors = require(script.Parent.Parent.factory.Colors)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Crew = require("./Crew")
local Cues = require("./Cues")
local Effects = require(script.Parent.Parent.factory.Effects)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Pieces = require(script.Parent.Parent.factory.Pieces)
local Popups = require("./Popups")
local Shake = require("../juice/Shake")
local SoftGlow = require(script.Parent.Parent.factory.SoftGlow)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Strikes = require(ReplicatedStorage.Shared.rules.Strikes)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../ui/Theme")
local WorldLabels = require("../ui/WorldLabels")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local Wording = require("../ui/Wording")
local FrameProbe = require("../FrameProbe")

-- What the server says about one.
export type Wired = {
	id: number,
	plot: number,
	floor: number,
	x: number,
	y: number,
	z: number,
	size: number,
	item: string,
	left: number,
	needed: number,
	-- A new player's own, which came without an event.
	mini: boolean,
	-- When it goes if it isn't mined, on the server's clock, or 0.
	endsAt: number,
	-- The Giant Geode's: how many players have hit it.
	crew: number?,
}

type Set = { parts: { BasePart }, pieces: { Pieces.Piece } }

type Drawn = {
	wired: Wired,
	-- One set of parts for each model it has shown, made the first time.
	sets: { [string]: Set },
	shownModel: string?,
	-- Carries the light, the sparks and the label, on whichever model is shown.
	carrier: Attachment,
	light: PointLight,
	-- The glow on the ground under a landed meteor, which fades out to nothing at its edge. None for the Giant Geode,
	-- which has its stage.
	ring: SoftGlow.Glow?,
	label: TextLabel,
	bar: Frame?,
	-- Under the Giant Geode's meter, how many are hitting it.
	crewLabel: TextLabel?,
	sparks: ParticleEmitter,
	-- Falling until this time on os.clock().
	landsAt: number,
	fallFrom: Vector3,
	-- Shakes for a moment after a hit.
	shook: number,
	isGeode: boolean,
	stage: number,
	-- Its own turn, so they don't all face the same way.
	yaw: number,
	tint: Color3,
	-- Whether it has to be put in place again this frame.
	moved: boolean,
}

local Meteors = {}

local MOST_METEORS = 24
local FALL_SECONDS = 0.9
local FALL_STUDS = 70
-- Within this many studs a landing is heard and felt.
local NEAR_STUDS = 150
local SHAKE_SECONDS = 0.25
local METEOR_ART = Visuals.meteors
-- How far above the ground the glow is, so it clears the floor's raised tiles, as the line-stop glow does.
local RING_LIFT = 0.35
local GEMS = { "gem_common", "gem_uncommon", "gem_rare", "gem_epic", "gem_legendary", "gem_mythic", "gem_secret" }

local drawn: { [number]: Drawn } = {}
local spareMeteors: { Drawn } = {}
local madeMeteors = 0
local geodeModel: Drawn? = nil
local folder: Folder? = nil

local function parentOf(): Folder
	if folder == nil then
		local made = Instance.new("Folder")
		made.Name = "EventRocks"
		made.Parent = workspace
		folder = made
	end
	return folder :: Folder
end

local function centreOf(wired: Wired): Vector3
	return Vector3.new(wired.x, wired.y, wired.z)
end

-- Whether this player may hit it: their own plot's, the Giant Geode, or a ledge's they have got down to.
local function isMine(wired: Wired): boolean
	if wired.plot ~= 0 then
		return wired.plot == SimClient.localPlot()
	end
	return wired.floor <= Store.deepestFloor()
end

-- The Giant Geode's label: its name and hits, its meter, and its crew under that, in shares of its height.
local GEODE_LABEL = { wide = 260, high = 104, name = 0.37, bar = { 0.43, 0.26 }, crew = { 0.73, 0.27 } }

local function newLabel(parent: Instance, height: number, withBar: boolean): (TextLabel, Frame?, TextLabel?)
	local billboard = Instance.new("BillboardGui")
	billboard.Size =
		UDim2.fromOffset(if withBar then GEODE_LABEL.wide else 140, if withBar then GEODE_LABEL.high else 34)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.MaxDistance = if withBar then 400 else 120
	billboard.Parent = parent
	-- Not drawn behind the HUD, such as the guide's line or the quest card.
	WorldLabels.keepClear(billboard)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, if withBar then GEODE_LABEL.name else 1)
	label.FontFace = Theme.fonts.display
	label.TextScaled = true
	label.TextColor3 = Theme.colors.white
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.colors.ink
	stroke.Thickness = 3
	stroke.Parent = label
	label.Parent = billboard
	if not withBar then
		return label, nil, nil
	end
	local track = Instance.new("Frame")
	track.BackgroundColor3 = Theme.colors.track
	track.Position = UDim2.fromScale(0.05, GEODE_LABEL.bar[1])
	track.Size = UDim2.fromScale(0.9, GEODE_LABEL.bar[2])
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = track
	local outline = Instance.new("UIStroke")
	outline.Color = Theme.colors.ink
	outline.Thickness = 3
	outline.Parent = track
	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = Colors.of(Visuals.events.giantGeode)
	bar.Size = UDim2.fromScale(0, 1)
	corner:Clone().Parent = bar
	bar.Parent = track
	track.Parent = billboard
	-- Its crew, in the Geode's pink, so that it reads as something everyone is doing together.
	local crew = label:Clone()
	crew.Name = "Crew"
	crew.Position = UDim2.fromScale(0, GEODE_LABEL.crew[1])
	crew.Size = UDim2.fromScale(1, GEODE_LABEL.crew[2])
	crew.TextColor3 = Colors.glow(Visuals.events.giantGeode)
	crew.Text = ""
	crew.Parent = billboard
	return label, bar, crew
end

local function newSparks(parent: Instance, color: Color3): ParticleEmitter
	local sparks = Instance.new("ParticleEmitter")
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4), color)
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(0.4, 0.8)
	sparks.Speed = NumberRange.new(10, 22)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Acceleration = Vector3.new(0, -30, 0)
	sparks.Rate = 0
	sparks.Parent = parent
	return sparks
end

local function newDrawn(isGeode: boolean): Drawn
	local carrier = Instance.new("Attachment")
	carrier.Name = if isGeode then "GiantGeode" else "Meteor"
	local glow = Colors.glow(if isGeode then Visuals.events.giantGeode else Visuals.events.meteorGlow)
	local light = Instance.new("PointLight")
	light.Color = glow
	light.Range = if isGeode then 40 else 16
	light.Brightness = if isGeode then 3 else 2
	light.Parent = carrier
	local label, bar, crewLabel = newLabel(carrier, if isGeode then 14 else 4, isGeode)
	local ring: SoftGlow.Glow? = nil
	if not isGeode then
		local made = SoftGlow.new(glow, nil, METEOR_ART.ring.strong, METEOR_ART.ring.faint)
		made.part.Name = "MeteorRing"
		made:fade(METEOR_ART.ring.fade)
		ring = made
	end
	return {
		wired = nil :: any,
		sets = {},
		shownModel = nil,
		carrier = carrier,
		light = light,
		ring = ring,
		label = label,
		bar = bar,
		crewLabel = crewLabel,
		sparks = newSparks(carrier, glow),
		landsAt = 0,
		fallFrom = Vector3.zero,
		shook = 0,
		isGeode = isGeode,
		stage = 1,
		yaw = 0,
		tint = Color3.new(1, 1, 1),
		moved = true,
	}
end

local function isGeode(wired: Wired): boolean
	return wired.item == "geode" and wired.plot == 0 and wired.floor == 0
end

local function newSet(model: string): Set
	local pieces = Pieces.of(model)
	local parts: { BasePart } = {}
	for index, piece in pieces do
		local part = piece.part:Clone()
		Pieces.still(part, part.Color, part.Material)
		parts[index] = part
	end
	return { parts = parts, pieces = pieces }
end

-- Shows one of its models, putting the others away.
local function showModel(one: Drawn, model: string?)
	if one.shownModel == model then
		return
	end
	local old = if one.shownModel then one.sets[one.shownModel] else nil
	if old then
		for _, part in old.parts do
			part.Parent = nil
		end
	end
	one.shownModel = model
	one.moved = true
	local ring = one.ring
	if ring then
		-- Only once it has landed.
		ring.part.Parent = if model ~= nil and model ~= METEOR_ART.falling then parentOf() else nil
	end
	if model == nil then
		one.carrier.Parent = nil
		return
	end
	local set = one.sets[model]
	if set == nil then
		set = newSet(model)
		one.sets[model] = set
	end
	local parent = parentOf()
	local seam = METEOR_ART.seam
	for index, part in set.parts do
		local role = set.pieces[index].role
		if role == "Tint" then
			part.Color = one.tint
		elseif role == "Glow" and not one.isGeode then
			part.Color = Color3.new(seam, seam, seam)
		end
		part.Transparency = 0
		part.Parent = parent
	end
	one.carrier.Parent = set.parts[1]
end

-- How many stages of breaking it has, and which it shows now.
local function stageOf(one: Drawn): number
	local wired = one.wired
	if one.isGeode then
		return Strikes.geodeStage(wired.needed - wired.left, wired.needed)
	end
	local stage = Strikes.stageOf(wired.needed - wired.left, wired.needed, #METEOR_ART.stages)
	return if wired.mini then math.max(stage, METEOR_ART.miniStage) else stage
end

local function modelOf(one: Drawn, falling: boolean): string
	if one.isGeode then
		return Visuals.giantGeode[one.stage]
	end
	return if falling then METEOR_ART.falling else METEOR_ART.stages[one.stage]
end

-- How much bigger than its model it's drawn.
local function scaleOf(one: Drawn): number
	if one.isGeode then
		return one.wired.size / Pieces.of(Visuals.giantGeode[1])[1].size.X
	end
	local first = Pieces.of(METEOR_ART.stages[1])[1].size
	return one.wired.size * METEOR_ART.across / math.max(first.X, first.Z)
end

local function place(set: Set, at: CFrame, scale: number)
	local parts, frames = table.create(#set.parts), table.create(#set.parts)
	for index, piece in set.pieces do
		local part = set.parts[index]
		local size = piece.size * scale
		if part.Size ~= size then
			part.Size = size
		end
		parts[index] = part
		frames[index] = at * (piece.offset.Rotation + piece.offset.Position * scale)
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Where its model stands: on the ground under its middle, turned its own way, or facing the shaft for the Giant Geode.
local function standing(one: Drawn, clock: number): CFrame
	local centre = centreOf(one.wired)
	local foot = centre - Vector3.yAxis * (one.wired.size / 2)
	local wobble = if clock < one.shook
		then Vector3.new(math.sin(clock * 90), 0, math.cos(clock * 77)) * 0.3
		else Vector3.zero
	if one.isGeode then
		return CFrame.lookAt(foot, Vector3.new(0, foot.Y, 0)) + wobble
	end
	return CFrame.new(foot + wobble) * CFrame.Angles(0, one.yaw, 0)
end

-- Its falling model, nose first along the way down, with the trail behind it.
local function falling(one: Drawn, at: Vector3): CFrame
	local back = one.fallFrom - centreOf(one.wired)
	local up = if back.Magnitude > 0 then back.Unit else Vector3.yAxis
	local side = up:Cross(Vector3.zAxis)
	if side.Magnitude < 0.01 then
		side = Vector3.xAxis
	end
	local rock = Pieces.of(METEOR_ART.falling)[1].offset.Position.Y * scaleOf(one)
	return CFrame.fromMatrix(at - up * rock, side.Unit, up)
end

-- A meteor's label counts down its time in its last this many seconds, so it doesn't vanish without warning.
local WARN_SECONDS = 15

local function setLabel(one: Drawn)
	local wired = one.wired
	if one.isGeode then
		one.label.Text = Text.fill(
			Strings.events.geodeHits,
			{ name = Strings.events.geodeStage, count = wired.needed - wired.left, target = wired.needed }
		)
		if one.bar then
			one.bar.Size = UDim2.fromScale(1 - wired.left / math.max(wired.needed, 1), 1)
		end
		if one.crewLabel then
			one.crewLabel.Text = Wording.crew(wired.crew or 0)
		end
		return
	end
	local left = if (wired.endsAt or 0) > 0 then wired.endsAt - workspace:GetServerTimeNow() else math.huge
	local text = if left <= WARN_SECONDS
		then Text.fill(
			Strings.events.hitsLeftTimed,
			{ count = wired.left, time = NumberFormat.time(math.max(math.ceil(left), 0)) }
		)
		else Text.fill(Strings.events.hitsLeft, { count = wired.left })
	if one.label.Text ~= text then
		one.label.Text = text
	end
end

local function nearCamera(position: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - position).Magnitude < NEAR_STUDS
end

local function putAway(one: Drawn)
	showModel(one, nil)
	if not one.isGeode then
		table.insert(spareMeteors, one)
	end
end

local function release(id: number)
	local one = drawn[id]
	if one == nil then
		return
	end
	drawn[id] = nil
	putAway(one)
end

local function add(wired: Wired, falls: boolean)
	if not isMine(wired) then
		return
	end
	local one = drawn[wired.id]
	if one == nil then
		if isGeode(wired) then
			local geode = geodeModel or newDrawn(true)
			geodeModel = geode
			one = geode
		else
			local spare = table.remove(spareMeteors)
			if spare == nil and madeMeteors >= MOST_METEORS then
				return
			end
			if spare == nil then
				madeMeteors += 1
			end
			one = spare or newDrawn(false)
		end
		drawn[wired.id] = one :: Drawn
	end
	local shown = one :: Drawn
	shown.wired = wired
	shown.landsAt = if falls then os.clock() + FALL_SECONDS + math.random() * 0.6 else 0
	shown.fallFrom = centreOf(wired) + Vector3.new(math.random(-20, 20), FALL_STUDS, math.random(-20, 20))
	shown.yaw = (wired.id * 2.39996) % (2 * math.pi)
	local art = Visuals.items[wired.item]
	shown.tint = if art then Colors.of(art.color) else Color3.new(1, 1, 1)
	if not shown.isGeode then
		shown.light.Range = math.min(wired.size * METEOR_ART.lightAcross, 60)
	end
	local ring = shown.ring
	if ring then
		local colors = METEOR_ART.ring.colors
		local across = wired.size * METEOR_ART.ring.across
		ring:tint(Colors.glow(colors[math.clamp(wired.floor, 1, #colors)]))
		ring.part.Size = Vector3.new(across, SoftGlow.THICK, across)
		local foot = centreOf(wired) - Vector3.yAxis * (wired.size / 2 - RING_LIFT)
		ring.part.CFrame = CFrame.new(foot)
	end
	shown.stage = stageOf(shown)
	-- Out of sight until it starts to fall.
	showModel(shown, nil)
	showModel(shown, if falls then nil else modelOf(shown, false))
	shown.moved = true
	setLabel(shown)
	if wired.mini and falls then
		Store.toast(Strings.events.miniMeteor, "rare", "meteor")
	end
end

-- Where it breaks: a burst of its colour, and of every gem for the Giant Geode.
local function crack(one: Drawn, big: boolean)
	local centre = centreOf(one.wired)
	local glow = if one.isGeode then Colors.glow(Visuals.events.giantGeode) else one.tint
	one.sparks.Color = ColorSequence.new(glow:Lerp(Color3.new(1, 1, 1), 0.4), glow)
	one.sparks:Emit(if big then 80 else 36)
	Effects.dust(centre - Vector3.yAxis * (one.wired.size / 2), if big then 24 else 12)
	Effects.ring(centre - Vector3.yAxis * (one.wired.size / 2), glow, one.wired.size * (if big then 3.5 else 2))
	if one.isGeode then
		for index, gem in GEMS do
			if big or index % 2 == 1 then
				Effects.burst(
					centre + Vector3.yAxis * (one.wired.size / 4),
					Colors.glow(Visuals.items[gem].color),
					18,
					true
				)
			end
		end
		Shake.add(if big then 0.6 else 0.3)
	end
	Cues.play(if big and one.isGeode then "GeodeCrack" else "Crack", centre)
end

local function struck(id: number, left: number, crew: number?, hitters: { Crew.Hitter }?)
	local one = drawn[id]
	if one == nil then
		return
	end
	one.wired.left = left
	if one.isGeode then
		one.wired.crew = math.max(crew or 0, one.wired.crew or 0)
		if hitters and #hitters > 0 then
			Crew.hits(hitters, centreOf(one.wired), one.wired.size)
		end
	end
	one.shook = os.clock() + SHAKE_SECONDS
	one.moved = true
	setLabel(one)
	local glow = if one.isGeode then Colors.glow(Visuals.events.giantGeode) else Colors.glow(Visuals.events.meteorGlow)
	one.sparks.Color = ColorSequence.new(glow:Lerp(Color3.new(1, 1, 1), 0.4), glow)
	one.sparks:Emit(if one.isGeode then 6 else 10)
	local stage = stageOf(one)
	if stage ~= one.stage then
		one.stage = stage
		if one.landsAt == 0 then
			showModel(one, modelOf(one, false))
		end
		crack(one, false)
	end
end

-- When a meteor last said it faded, so that a shower ending at once says it only once.
local FADED_SECONDS = 3
local toldFadedAt = -math.huge

local function gone(id: number, mined: boolean)
	local one = drawn[id]
	if one == nil then
		return
	end
	if mined then
		drawn[id] = nil
		crack(one, true)
		-- The parts go at once, and the sparks fly on for a moment before they're put away with them.
		local set = if one.shownModel then one.sets[one.shownModel] else nil
		if set then
			for _, part in set.parts do
				part.Transparency = 1
			end
		end
		if one.ring then
			one.ring.part.Parent = nil
		end
		task.delay(0.85, function()
			if drawn[id] == nil and one.wired.id == id then
				putAway(one)
			end
		end)
		return
	end
	-- Its time ran out. It goes in a puff, and says so, rather than just vanishing.
	if not one.isGeode and one.landsAt == 0 and one.shownModel then
		local centre = centreOf(one.wired)
		Effects.burst(centre, Colors.glow(Visuals.events.meteorGlow), 16)
		Effects.dust(centre - Vector3.yAxis * one.wired.size / 2, 10)
		local billboard = one.label.Parent :: BillboardGui
		if billboard.Enabled and os.clock() - toldFadedAt > FADED_SECONDS then
			toldFadedAt = os.clock()
			Popups.show(centre + Vector3.yAxis * 2, Strings.events.meteorFaded, Theme.colors.white)
		end
	end
	release(id)
end

function Meteors.hear(message: any)
	if message.kind == "Strikes" then
		if message.all then
			for id in drawn do
				release(id)
			end
		end
		for _, wired in message.strikes do
			add(wired, not message.all)
		end
	elseif message.kind == "Struck" then
		struck(message.id, message.left, message.crew, message.hitters)
	elseif message.kind == "StrikeGone" then
		gone(message.id, message.mined)
	end
end

-- Targeting, for the pickaxe -------------------------------------------------------------------------------------------

local function reachOf(one: Drawn): number
	return if one.isGeode then Content.events.giantGeode.reachStuds else Content.handTools.pickaxe.reachStuds
end

local function isLanded(one: Drawn): boolean
	return os.clock() >= one.landsAt
end

-- The nearest within reach of a position, and its middle.
function Meteors.nearest(position: Vector3): (number?, Vector3?)
	local best, bestStuds, at = nil, math.huge, nil
	for id, one in drawn do
		if isLanded(one) then
			local centre = centreOf(one.wired)
			local studs = (centre - position).Magnitude - one.wired.size / 2
			if studs <= reachOf(one) and studs < bestStuds then
				best, bestStuds, at = id, studs, centre
			end
		end
	end
	return best, at
end

-- The one a ray from the camera passes through, if it's within reach of a position.
function Meteors.along(origin: Vector3, direction: Vector3, position: Vector3): (number?, Vector3?)
	local unit = direction.Unit
	local best, bestAlong, at = nil, math.huge, nil
	for id, one in drawn do
		if isLanded(one) then
			local centre = centreOf(one.wired)
			local along = (centre - origin):Dot(unit)
			local closest = origin + unit * along
			local radius = one.wired.size / 2
			local fromPlayer = (centre - position).Magnitude - radius
			if along > 0 and (closest - centre).Magnitude <= radius and fromPlayer <= reachOf(one) then
				if along < bestAlong then
					best, bestAlong, at = id, along, centre
				end
			end
		end
	end
	return best, at
end

function Meteors.centre(id: number): Vector3?
	local one = drawn[id]
	return if one then centreOf(one.wired) else nil
end

function Meteors.item(id: number): string?
	local one = drawn[id]
	return if one then one.wired.item else nil
end

function Meteors.shake(id: number)
	local one = drawn[id]
	if one then
		one.shook = os.clock() + SHAKE_SECONDS
	end
end

-- Moving them ---------------------------------------------------------------------------------------------------------

-- Whether the camera is where the Giant Geode can be seen: on the Top Level or layer 1.
local function rimSeen(): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and WorldConfig.layerOfY(camera.CFrame.Y) == 1
end

-- Whether the camera is inside a floor of a plot, between its deck and its ceiling, so a label there isn't seen through
-- the deck from the floor below or the ceiling from the floor above.
local function onFloor(cameraY: number, floor: number): boolean
	local deck = WorldConfig.floorY(floor)
	return cameraY >= deck - 2 and cameraY < deck + WorldConfig.FLOOR_HEIGHT - WorldConfig.SLAB_THICKNESS
end

local function frame()
	local clock = os.clock()
	local onRim = rimSeen()
	local camera = workspace.CurrentCamera
	local cameraY = if camera then camera.CFrame.Y else 0
	for _, one in drawn do
		local centre = centreOf(one.wired)
		-- Its label shows once it has landed, and a plot's only from the floor it is on.
		local labelled = one.landsAt == 0
			and (if one.isGeode then onRim elseif one.wired.plot ~= 0 then onFloor(cameraY, one.wired.floor) else true)
		local billboard = one.label.Parent :: BillboardGui
		if billboard.Enabled ~= labelled then
			billboard.Enabled = labelled
		end
		if labelled and not one.isGeode then
			setLabel(one)
		end
		if one.isGeode and one.landsAt == 0 then
			-- Put away while it can't be seen, and back as it was.
			if not onRim and one.shownModel then
				showModel(one, nil)
			elseif onRim and one.shownModel == nil then
				showModel(one, modelOf(one, false))
			end
		end
		if clock < one.landsAt then
			local through = 1 - (one.landsAt - clock) / FALL_SECONDS
			if through >= 0 then
				local model = modelOf(one, true)
				showModel(one, model)
				local at = one.fallFrom:Lerp(centre, through * through)
				-- The Giant Geode drops straight down, as it stands.
				local pose = if one.isGeode then standing(one, clock) + (at - centre) else falling(one, at)
				place(one.sets[model], pose, scaleOf(one))
				one.carrier.WorldPosition = at
				if math.random() < 0.5 then
					Effects.burst(at, Colors.glow(Visuals.events.meteorGlow), 3)
				end
			end
		else
			if one.landsAt > 0 then
				one.landsAt = 0
				showModel(one, modelOf(one, false))
				local foot = centre - Vector3.yAxis * one.wired.size / 2
				one.sparks:Emit(24)
				Effects.dust(foot, 12)
				Effects.ring(foot, Colors.glow(Visuals.events.meteorGlow), one.wired.size * 2.5)
				if nearCamera(centre) then
					Cues.play("MeteorLand", centre)
				end
			end
			if one.moved or clock < one.shook + 0.1 then
				one.moved = clock < one.shook
				local model = one.shownModel
				if model then
					place(one.sets[model], standing(one, clock), scaleOf(one))
					one.carrier.WorldPosition = centre
				end
			end
		end
		local pulse = math.sin(clock * 4 + one.wired.id)
		one.light.Brightness = (if one.isGeode then 3 else METEOR_ART.light) + pulse
		local ring = one.ring
		if ring and ring.part.Parent then
			ring:fade(METEOR_ART.ring.fade + METEOR_ART.ring.pulse * (1 + pulse) / 2)
		end
	end
end

function Meteors.start()
	RunService.Heartbeat:Connect(FrameProbe.wrap("play.Meteors", frame))
	Players.LocalPlayer:GetAttributeChangedSignal("PlotIndex"):Connect(function()
		-- Another plot's meteors aren't this player's any more.
		for id, one in drawn do
			if not isMine(one.wired) then
				release(id)
			end
		end
	end)
end

-- What is drawn, for tests and for counting parts.
function Meteors.state(): any
	local list = {}
	for id, one in drawn do
		table.insert(list, {
			id = id,
			plot = one.wired.plot,
			floor = one.wired.floor,
			left = one.wired.left,
			stage = one.stage,
			model = one.shownModel,
		})
	end
	local parts = 0
	for _, part in parentOf():GetChildren() do
		if part:IsA("BasePart") then
			parts += 1
		end
	end
	return { strikes = list, madeMeteors = madeMeteors, parts = parts }
end

return Meteors
