--!strict
-- What the server's events bring to mine: meteors that fall on the player's floors and on the public ledges, and the
-- Giant Geode on the Top Rim with everyone's hits on one meter. Only the ones this player can hit are drawn; another
-- plot's meteors are its owner's. Parts are reused, and there are never more than a few dozen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Colors = require(script.Parent.Parent.factory.Colors)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Cues = require("./Cues")
local Effects = require(script.Parent.Parent.factory.Effects)
local Pieces = require(script.Parent.Parent.factory.Pieces)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../ui/Theme")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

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
}

type Drawn = {
	wired: Wired,
	model: Model,
	body: Part,
	glows: { Part },
	light: PointLight,
	label: TextLabel,
	bar: Frame?,
	sparks: ParticleEmitter,
	-- Falling until this time on os.clock().
	landsAt: number,
	fallFrom: Vector3,
	-- Shakes for a moment after a hit.
	shook: number,
	isGeode: boolean,
}

local Meteors = {}

local MOST_METEORS = 24
local FALL_SECONDS = 0.9
local FALL_STUDS = 70
-- Within this many studs a landing is heard and felt.
local NEAR_STUDS = 150
local SHAKE_SECONDS = 0.25
local CRACKS = 4
local CRYSTALS = 7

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

local function newLabel(parent: Instance, height: number, withBar: boolean): (TextLabel, Frame?)
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(if withBar then 260 else 140, if withBar then 76 else 34)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.MaxDistance = if withBar then 400 else 120
	billboard.Parent = parent
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, if withBar then 0.5 else 1)
	label.FontFace = Theme.fonts.display
	label.TextScaled = true
	label.TextColor3 = Theme.colors.white
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.colors.ink
	stroke.Thickness = 3
	stroke.Parent = label
	label.Parent = billboard
	if not withBar then
		return label, nil
	end
	local track = Instance.new("Frame")
	track.BackgroundColor3 = Theme.colors.track
	track.Position = UDim2.fromScale(0.05, 0.58)
	track.Size = UDim2.fromScale(0.9, 0.36)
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
	return label, bar
end

local function newSparks(parent: Instance, color: Color3): ParticleEmitter
	local attachment = Instance.new("Attachment")
	attachment.Parent = parent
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
	sparks.Parent = attachment
	return sparks
end

local function newMeteor(): Drawn
	madeMeteors += 1
	local model = Instance.new("Model")
	model.Name = "Meteor"
	local body = Pieces.block(Vector3.one, Colors.of(Visuals.events.meteorRock))
	body.Shape = Enum.PartType.Ball
	body.Parent = model
	local glow = Colors.glow(Visuals.events.meteorGlow)
	local glows = {}
	for _ = 1, CRACKS do
		local crack = Pieces.block(Vector3.one, glow, Enum.Material.Neon)
		crack.Parent = model
		table.insert(glows, crack)
	end
	local light = Instance.new("PointLight")
	light.Color = glow
	light.Range = 16
	light.Brightness = 2
	light.Parent = body
	local label = newLabel(body, 4, false)
	local sparks = newSparks(body, glow)
	model.PrimaryPart = body
	return {
		wired = nil :: any,
		model = model,
		body = body,
		glows = glows,
		light = light,
		label = label,
		bar = nil,
		sparks = sparks,
		landsAt = 0,
		fallFrom = Vector3.zero,
		shook = 0,
		isGeode = false,
	}
end

local function newGeode(): Drawn
	local model = Instance.new("Model")
	model.Name = "GiantGeode"
	local body = Pieces.block(Vector3.one, Colors.of("#3a2458"))
	body.Shape = Enum.PartType.Ball
	body.Parent = model
	local glow = Colors.glow(Visuals.events.giantGeode)
	local glows = {}
	for _ = 1, CRYSTALS do
		local crystal = Pieces.block(Vector3.one, glow, Enum.Material.Neon)
		crystal.Parent = model
		table.insert(glows, crystal)
	end
	-- The stage it sits on.
	local stage = Pieces.block(Vector3.one, Colors.of("#2a1846"))
	stage.Shape = Enum.PartType.Cylinder
	stage.Parent = model
	table.insert(glows, stage)
	local light = Instance.new("PointLight")
	light.Color = glow
	light.Range = 40
	light.Brightness = 3
	light.Parent = body
	local label, bar = newLabel(body, 14, true)
	local sparks = newSparks(body, glow)
	model.PrimaryPart = body
	return {
		wired = nil :: any,
		model = model,
		body = body,
		glows = glows,
		light = light,
		label = label,
		bar = bar,
		sparks = sparks,
		landsAt = 0,
		fallFrom = Vector3.zero,
		shook = 0,
		isGeode = true,
	}
end

local function isGeode(wired: Wired): boolean
	return wired.item == "geode" and wired.plot == 0 and wired.floor == 0
end

-- Lays its parts out around where it is now, shrinking as it's mined.
local function arrange(one: Drawn, centre: Vector3, clock: number)
	local wired = one.wired
	local worn = if one.isGeode then 1 else 0.55 + 0.45 * wired.left / math.max(wired.needed, 1)
	local size = wired.size * worn
	local wobble = if clock < one.shook
		then Vector3.new(math.sin(clock * 90), 0, math.cos(clock * 77)) * 0.3
		else Vector3.zero
	local at = CFrame.new(centre + wobble)
	one.body.Size = Vector3.one * size
	one.body.CFrame = at
	local count = if one.isGeode then CRYSTALS else CRACKS
	for index = 1, count do
		local part = one.glows[index]
		-- Spread round the ball, each at its own tilt.
		local turn = index / count * 2 * math.pi + wired.id
		local tilt = math.rad(if index % 2 == 0 then 35 else -20)
		local out = CFrame.Angles(0, turn, 0) * CFrame.Angles(tilt, 0, 0)
		if one.isGeode then
			local long = size * (0.45 + 0.1 * (index % 3))
			part.Size = Vector3.new(size * 0.18, long, size * 0.18)
			part.CFrame = at * out * CFrame.new(0, 0, -size * 0.42) * CFrame.Angles(math.rad(-70), 0, 0)
		else
			part.Size = Vector3.new(size * 0.12, size * 0.55, size * 0.12)
			part.CFrame = at * out * CFrame.new(0, 0, -size * 0.47)
		end
	end
	if one.isGeode then
		local stage = one.glows[CRYSTALS + 1]
		stage.Size = Vector3.new(1.5, size * 1.6, size * 1.6)
		stage.CFrame = CFrame.new(centre - Vector3.yAxis * (size / 2 + 2.25)) * CFrame.Angles(0, 0, math.pi / 2)
	end
	one.light.Brightness = 2 + math.sin(clock * 4 + wired.id)
end

local function setLabel(one: Drawn)
	local wired = one.wired
	if one.isGeode then
		one.label.Text = `{Strings.events.geodeStage}  {wired.needed - wired.left} / {wired.needed}`
		if one.bar then
			one.bar.Size = UDim2.fromScale(1 - wired.left / math.max(wired.needed, 1), 1)
		end
	else
		one.label.Text = Text.fill(Strings.events.hitsLeft, { count = wired.left })
	end
end

local function nearCamera(position: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - position).Magnitude < NEAR_STUDS
end

local function release(id: number)
	local one = drawn[id]
	if one == nil then
		return
	end
	drawn[id] = nil
	one.model.Parent = nil
	if one.isGeode then
		return
	end
	table.insert(spareMeteors, one)
end

local function add(wired: Wired, falls: boolean)
	if not isMine(wired) then
		return
	end
	local one = drawn[wired.id]
	if one == nil then
		if isGeode(wired) then
			local geode = geodeModel or newGeode()
			geodeModel = geode
			one = geode
		else
			local spare = table.remove(spareMeteors)
			if spare == nil and madeMeteors >= MOST_METEORS then
				return
			end
			one = spare or newMeteor()
		end
		drawn[wired.id] = one :: Drawn
	end
	local shown = one :: Drawn
	shown.wired = wired
	shown.landsAt = if falls then os.clock() + FALL_SECONDS + math.random() * 0.6 else 0
	shown.fallFrom = centreOf(wired) + Vector3.new(math.random(-20, 20), FALL_STUDS, math.random(-20, 20))
	setLabel(shown)
	shown.model.Parent = parentOf()
	if wired.mini and falls then
		Store.toast(Strings.events.miniMeteor, "rare", "meteor")
	end
end

local function struck(id: number, left: number)
	local one = drawn[id]
	if one == nil then
		return
	end
	one.wired.left = left
	one.shook = os.clock() + SHAKE_SECONDS
	setLabel(one)
	local color = if one.isGeode then Colors.glow(Visuals.events.giantGeode) else Colors.glow(Visuals.events.meteorGlow)
	one.sparks.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4), color)
	one.sparks:Emit(if one.isGeode then 6 else 10)
end

local function gone(id: number, mined: boolean)
	local one = drawn[id]
	if one == nil then
		return
	end
	local centre = one.body.Position
	if mined then
		one.sparks:Emit(if one.isGeode then 80 else 30)
		Effects.ring(centre - Vector3.yAxis * (one.wired.size / 2), one.glows[1].Color, one.wired.size * 3)
		if one.isGeode then
			Cues.play("GeodeCrack")
		end
		-- The parts go at once, and the sparks fly on for a moment before they're put away with them.
		drawn[id] = nil
		local function show(transparency: number)
			one.body.Transparency = transparency
			for _, part in one.glows do
				part.Transparency = transparency
			end
		end
		show(1)
		task.delay(0.85, function()
			one.model.Parent = nil
			show(0)
			if not one.isGeode then
				table.insert(spareMeteors, one)
			end
		end)
		return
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
		struck(message.id, message.left)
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

local function frame()
	local clock = os.clock()
	for _, one in drawn do
		local centre = centreOf(one.wired)
		if clock < one.landsAt then
			local through = 1 - (one.landsAt - clock) / FALL_SECONDS
			if through < 0 then
				-- Not falling yet: out of sight.
				arrange(one, one.fallFrom + Vector3.yAxis * 1000, clock)
			else
				arrange(one, one.fallFrom:Lerp(centre, through * through), clock)
				if math.random() < 0.5 then
					Effects.burst(one.body.Position, one.glows[1].Color, 3)
				end
			end
		else
			if one.landsAt > 0 then
				one.landsAt = 0
				one.sparks:Emit(24)
				Effects.dust(centre - Vector3.yAxis * one.wired.size / 2, 12)
				Effects.ring(centre - Vector3.yAxis * one.wired.size / 2, one.glows[1].Color, one.wired.size * 2.5)
				if nearCamera(centre) then
					Cues.play("MeteorLand", centre)
				end
			end
			arrange(one, centre, clock)
		end
	end
end

function Meteors.start()
	RunService.Heartbeat:Connect(frame)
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
		table.insert(list, { id = id, plot = one.wired.plot, floor = one.wired.floor, left = one.wired.left })
	end
	return {
		strikes = list,
		madeMeteors = madeMeteors,
		parts = madeMeteors * (1 + CRACKS) + (if geodeModel then CRYSTALS + 2 else 0),
	}
end

return Meteors
