--!strict
--# selene: allow(mixed_table)
-- The opening on joining. The title shows as soon as the client can draw, over a slow drift high in the shaft, while
-- the player's things load behind it. Play sweeps the camera down to their plot and settles it behind their character,
-- and then the HUD and the guide appear. A returning player gets a shorter arrival on the floor they were last on; reduced
-- motion cuts instead. Once per join: a LocalScript in PlayerScripts runs once, not on each respawn.
--
-- While it shows, the Store's cinematic is the "title" stage, so the HUD, the guide, cards and notices wait, and
-- anything that would take the camera waits for Store.waitForOpening.
--
-- It never traps the player (see Flow). Tooling skips it with the SkipTitle attribute on workspace, or the
-- "skipTitle" command through SimDebug; see tools/studio/README.md.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Comfort = require("../state/Comfort")
local Flow = require("./Flow")
local Input = require("../input/Input")
local Remembered = require("../state/Remembered")
local ScalingRoot = require("../ui/components/ScalingRoot")
local SimClient = require("../sim/SimClient")
local SimDebugClient = require("../sim/SimDebugClient")
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../ui/Theme")
local TitleView = require("../ui/TitleView")
local Vide = require(ReplicatedStorage.Packages.Vide)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Opening = {}

-- Tooling sets this on workspace to skip the title: before a playtest, or during one.
local SKIP_ATTRIBUTE = "SkipTitle"
local RENDER_STEP = "DeepbeltOpening"
local WATCH_SECONDS = 0.1

-- The title's shot: circling slowly high over the shaft, looking down past the glowing layers to the pool.
local TITLE_RADIUS = 58
local TITLE_HEIGHT = WorldConfig.RIM_Y + 62
local TITLE_LOOK = Vector3.new(0, WorldConfig.POOL_Y * 0.55, 0)
-- Radians a second, and a gentle rise and fall.
local ORBIT_SPEED = 0.045
local BOB_STUDS = 3
local TITLE_FIELD_OF_VIEW = 62
-- How much wider the view gets in the middle of the sweep.
local SWEEP_WIDEN = 14

-- Where the player stands: on floor 1, where the server put them; deeper, where the breakthrough ride ends, in front
-- of the Core. Either way facing the shaft.
local DEEP_LANDING = { x = 11.5, z = 20 }
local STANDING_STUDS = 3.2
-- Further than this from where they should be, the character is moved there.
local NEAR_STUDS = 16
-- Where the camera settles: at the default follow distance, behind and above, so the hand-over doesn't jump.
local FOLLOW_STUDS = 12.5
local FOLLOW_PITCH = math.rad(22)
-- The follow camera looks at a point this far above the character's root.
local FOCUS_UP = 1.5

-- The marker over the player as the camera lands, and how long it stays after they have control: not long, as the
-- guide's first prompt comes up in the same part of the screen.
local MARKER_FROM = 0.5
local MARKER_SECONDS = 0.8

local state: Flow.State = Flow.new(os.clock())
local phase = Vide.source("loading" :: string)
local dark = Vide.source(0)
local arrival: Flow.Arrival? = nil
local started = false
local finished = false
local unmount: (() -> ())? = nil
local marker: BillboardGui? = nil
-- Timings for tooling: since the client began (time()), and between steps (os.clock()).
local timings = {
	drawnAt = nil :: number?,
	readyAt = nil :: number?,
	pressedAt = nil :: number?,
	controlAt = nil :: number?,
	playToControl = nil :: number?,
}
-- The shot the sweep starts from, and the one it ends on.
local fromShot: CFrame? = nil
local fromLook: Vector3? = nil
local fieldBefore = 70

local function rootOf(): BasePart?
	local character = Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root
	end
	return nil
end

local function plotIndex(): number?
	local index = SimClient.localPlot() or Players.LocalPlayer:GetAttribute("PlotIndex")
	return if type(index) == "number" then index else nil
end

local function openFloors(index: number): number
	local world = workspace:FindFirstChild("World")
	local plots = world and world:FindFirstChild("Plots")
	local model = plots and plots:FindFirstChild(`Plot{index}`)
	local open = model and model:GetAttribute("UnlockedFloors")
	return if type(open) == "number" then open else 1
end

-- The player's own controls: off while the title shows.
local function setControls(enabled: boolean)
	task.spawn(function()
		local scripts = Players.LocalPlayer:WaitForChild("PlayerScripts", 5)
		local module = scripts and scripts:WaitForChild("PlayerModule", 5)
		if module == nil then
			return
		end
		local ok, controls = pcall(function()
			return (require :: any)(module):GetControls()
		end)
		if ok and controls then
			if enabled then
				controls:Enable()
			else
				controls:Disable()
			end
		end
	end)
end

-- Shots ---------------------------------------------------------------------------------------------------------------

local function titleShot(clock: number): (CFrame, Vector3)
	local angle = clock * ORBIT_SPEED
	local eye = Vector3.new(
		math.sin(angle) * TITLE_RADIUS,
		TITLE_HEIGHT + math.sin(clock * 0.4) * BOB_STUDS,
		math.cos(angle) * TITLE_RADIUS
	)
	return CFrame.lookAt(eye, TITLE_LOOK), TITLE_LOOK
end

-- Where the player stands on a floor of their plot, facing the shaft.
local function landingOf(index: number, floor: number): CFrame
	local x, z = WorldConfig.rectCentre(WorldConfig.SPAWN)
	if floor > 1 then
		x, z = DEEP_LANDING.x, DEEP_LANDING.z
	end
	local at = WorldConfig.cellToWorld(index, floor, x, z).Position + Vector3.yAxis * STANDING_STUDS
	return CFrame.lookAt(at, Vector3.new(0, at.Y, 0))
end

-- Behind the player, where the follow camera would be.
local function endShot(landing: CFrame): (CFrame, Vector3)
	local focus = landing.Position + Vector3.yAxis * FOCUS_UP
	local back = -landing.LookVector
	local eye = focus
		+ back * (FOLLOW_STUDS * math.cos(FOLLOW_PITCH))
		+ Vector3.yAxis * (FOLLOW_STUDS * math.sin(FOLLOW_PITCH))
	return CFrame.lookAt(eye, focus), focus
end

local function bezier(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: number): Vector3
	local u = 1 - t
	return a * (u * u * u) + b * (3 * u * u * t) + c * (3 * u * t * t) + d * (t * t * t)
end

local function smooth(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- The sweep from the title down the shaft: out over the player's plot, down past its edge, and round beside them to
-- settle behind.
local function sweepShot(from: CFrame, fromAt: Vector3, landing: CFrame, t: number): CFrame
	local finish, focus = endShot(landing)
	local towardShaft = landing.LookVector
	local floorY = landing.Position.Y
	local outward = Vector3.new(landing.Position.X, 0, landing.Position.Z).Unit
	-- High over the shaft in front of their plot, then beside them.
	local over = outward * (WorldConfig.SHAFT_APOTHEM - 30) + Vector3.yAxis * (floorY + (from.Y - floorY) * 0.45)
	local beside = focus + towardShaft * 6 + landing.RightVector * 14 + Vector3.yAxis * 6
	local eye = bezier(from.Position, over, beside, finish.Position, t)
	local look = fromAt:Lerp(focus, smooth(t / 0.55))
	if t >= 1 then
		return finish
	end
	return CFrame.lookAt(eye, look)
end

-- The marker over the player ----------------------------------------------------------------------------------------

local function showMarker(landing: CFrame)
	if marker then
		return
	end
	local anchor = Instance.new("Attachment")
	anchor.Name = "YourMine"
	anchor.WorldPosition = landing.Position + Vector3.yAxis * 3
	anchor.Parent = workspace.Terrain

	local gui = Instance.new("BillboardGui")
	gui.Name = "YourMine"
	gui.Adornee = anchor
	gui.Size = UDim2.fromOffset(330, 76)
	-- Standing on the point just over their head.
	gui.SizeOffset = Vector2.new(0, 0.5)
	gui.LightInfluence = 0
	gui.MaxDistance = 400
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	marker = gui
	gui.Destroying:Connect(function()
		anchor:Destroy()
	end)

	local scale = Instance.new("UIScale")
	scale.Scale = if Comfort.still() then 1 else 0
	scale.Parent = gui

	local chip = Instance.new("Frame")
	chip.AnchorPoint = Vector2.new(0.5, 0)
	chip.Position = UDim2.fromScale(0.5, 0)
	chip.Size = UDim2.fromScale(1, 0.66)
	chip.BackgroundColor3 = Theme.fills.gold.bottom
	chip.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = chip
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.colors.ink
	stroke.Thickness = Theme.stroke.thick
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = chip
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(Theme.fills.gold.top, Theme.fills.gold.bottom)
	gradient.Parent = chip

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(0.86, 0.8)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.FontFace = Theme.fonts.display
	label.Text = Strings.opening.yourMine
	label.TextScaled = true
	label.TextColor3 = Theme.colors.white
	label.Parent = chip
	local textStroke = Instance.new("UIStroke")
	textStroke.Color = Theme.colors.ink
	textStroke.Thickness = 3
	textStroke.Parent = label

	-- Pointing down at them.
	local point = Instance.new("Frame")
	point.AnchorPoint = Vector2.new(0.5, 0.5)
	point.Position = UDim2.fromScale(0.5, 0.7)
	point.Size = UDim2.fromOffset(22, 22)
	point.Rotation = 45
	point.BackgroundColor3 = Theme.fills.gold.bottom
	point.ZIndex = 0
	point.Parent = gui
	local pointStroke = stroke:Clone()
	pointStroke.Parent = point

	if not Comfort.still() then
		TweenService:Create(scale, TweenInfo.new(0.45, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end
end

local function hideMarker()
	local gui = marker
	if gui == nil then
		return
	end
	local scale = gui:FindFirstChildOfClass("UIScale")
	if scale and not Comfort.still() then
		TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 })
			:Play()
		task.delay(0.3, function()
			gui:Destroy()
		end)
	else
		gui:Destroy()
	end
	marker = nil
end

-- Running it ------------------------------------------------------------------------------------------------------------

local landingFrame: CFrame? = nil

-- Puts the character where they land, if they aren't there already, and turns them to face the shaft, with the
-- camera behind them.
local function placeCharacter(landing: CFrame)
	local root = rootOf()
	if root == nil then
		return
	end
	local character = root.Parent :: Model
	if (root.Position - landing.Position).Magnitude <= NEAR_STUDS then
		character:PivotTo(CFrame.new(character:GetPivot().Position) * landing.Rotation)
	else
		character:PivotTo(landing)
	end
	root.AssemblyLinearVelocity = Vector3.zero
end

local function isReady(): boolean
	-- The floor they were last on comes with what the game remembers.
	return Store.loaded() and Store.quest() ~= 0 and Remembered.isLoaded() and plotIndex() ~= nil and rootOf() ~= nil
end

-- Hands over: the camera follows the player again, they can move, and the HUD and the guide come up.
local function finish(ending: Flow.Ending)
	if finished then
		return
	end
	finished = true
	local now = os.clock()
	state = if state.phase == "playing" then state else Flow.skip(state, now, ending)
	phase("playing")
	RunService:UnbindFromRenderStep(RENDER_STEP)

	-- Only an arrival lands them; a skip from tooling, a timeout or an error leaves the character be.
	local landing = if ending == "arrived" or ending == "skipped" then landingFrame else nil
	local camera = workspace.CurrentCamera
	if camera then
		if landing then
			placeCharacter(landing)
			camera.CFrame = endShot(landing)
		else
			local root = rootOf()
			if root then
				local facing = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
				camera.CFrame = endShot(CFrame.lookAt(root.Position, root.Position + facing))
			end
		end
		camera.FieldOfView = fieldBefore
		camera.CameraType = Enum.CameraType.Custom
	end
	dark(0)
	setControls(true)
	local cinematic = Store.cinematic()
	if cinematic and cinematic.stage == "title" then
		Store.setCinematic(nil)
	end
	if landing then
		showMarker(landing)
		task.delay(MARKER_SECONDS, hideMarker)
	end

	timings.controlAt = time()
	local pressedAt = timings.pressedAt
	if pressedAt then
		timings.playToControl = now - pressedAt
	end
	print(
		string.format(
			"[Deepbelt] control after the title (%s): title drawn at %.2f s, Play to control %.2f s",
			ending,
			timings.drawnAt or -1,
			timings.playToControl or -1
		)
	)
	local close = unmount
	unmount = nil
	if close then
		task.delay(0.7, close)
	end
end

-- Play, or a skip during the arrival.
function Opening.press()
	if finished then
		return
	end
	local now = os.clock()
	local before = state.phase
	state = Flow.press(state, now)
	if state.phase == before then
		return
	end
	if state.phase == "playing" then
		finish("skipped")
		return
	end
	-- Play: work out where they land and how.
	local index = plotIndex()
	if index == nil then
		finish("error")
		return
	end
	timings.pressedAt = now
	local deepest = math.max(Store.deepestFloor(), 1)
	local visit: Flow.Visit = {
		returning = Flow.isReturning({
			deepest = deepest,
			quest = Store.quest(),
			lifetime = Store.lifetime(),
			recores = Store.recore().count,
		}),
		deepest = deepest,
		open = openFloors(index),
		last = Remembered.floor(),
		still = Comfort.still(),
	}
	local chosen = Flow.arrival(visit)
	arrival = chosen
	local landing = landingOf(index, chosen.floor)
	landingFrame = landing
	placeCharacter(landing)
	phase("arriving")
	if chosen.kind == "cut" then
		task.spawn(function()
			local half = chosen.seconds / 2
			local startedAt = os.clock()
			while os.clock() - startedAt < half and not finished do
				dark((os.clock() - startedAt) / half)
				RunService.PreRender:Wait()
			end
			if finished then
				return
			end
			RunService:UnbindFromRenderStep(RENDER_STEP)
			local camera = workspace.CurrentCamera
			if camera then
				camera.CFrame = endShot(landing)
			end
			startedAt = os.clock()
			while os.clock() - startedAt < half and not finished do
				dark(1 - (os.clock() - startedAt) / half)
				RunService.PreRender:Wait()
			end
			state = Flow.arrived(state, os.clock())
			finish("arrived")
		end)
	end
end

-- Straight to play, for tooling.
function Opening.skip()
	if started and not finished then
		finish("tooling")
	end
end

local function step()
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	local now = os.clock()
	if state.phase == "arriving" then
		local chosen = arrival :: Flow.Arrival
		if chosen.kind == "cut" then
			return
		end
		local t = Flow.progress(state, now, chosen.seconds)
		local landing = landingFrame :: CFrame
		if fromShot == nil or fromLook == nil then
			fromShot, fromLook = titleShot(now)
		end
		camera.CFrame = sweepShot(fromShot :: CFrame, fromLook :: Vector3, landing, t)
		camera.FieldOfView = TITLE_FIELD_OF_VIEW
			+ (70 - TITLE_FIELD_OF_VIEW) * smooth(t)
			+ SWEEP_WIDEN * math.sin(math.pi * t)
		if t >= MARKER_FROM then
			showMarker(landing)
		end
		if t >= 1 then
			state = Flow.arrived(state, now)
			finish("arrived")
		end
		return
	end
	local shot, look = titleShot(now)
	camera.CFrame = shot
	camera.FieldOfView = TITLE_FIELD_OF_VIEW
	fromShot, fromLook = shot, look
end

-- Watches for the player's things arriving, a skip from tooling, and anything taking too long.
local function watch()
	while not finished do
		local now = os.clock()
		if workspace:GetAttribute(SKIP_ATTRIBUTE) == true then
			finish("tooling")
			return
		end
		if state.phase == "loading" and isReady() then
			state = Flow.ready(state, now)
			timings.readyAt = time()
			phase("title")
		end
		local seconds = if arrival then arrival.seconds else nil
		local before = state.phase
		state = Flow.tick(state, now, seconds)
		if state.phase == "playing" and before ~= "playing" then
			finish("timeout")
			return
		end
		task.wait(WATCH_SECONDS)
	end
end

local function addDebugCommands()
	SimDebugClient.add("title", function()
		return {
			phase = state.phase,
			ending = state.ending,
			showing = not finished and started,
			drawnAt = timings.drawnAt,
			readyAt = timings.readyAt,
			controlAt = timings.controlAt,
			playToControl = timings.playToControl,
		}
	end)
	SimDebugClient.add("skipTitle", Opening.skip)
	SimDebugClient.add("pressPlay", Opening.press)
	-- The Visual FX level (rules/VisualFx), as the saved setting would set it: 3 is Minimal, which cuts.
	SimDebugClient.add("visualFx", Comfort.set)
end

local function begin()
	started = true
	local camera = workspace.CurrentCamera
	fieldBefore = if camera then camera.FieldOfView else fieldBefore
	Store.setCinematic({ layer = 1, stage = "title" })
	setControls(false)
	Input.onPressed("Start", Opening.press)
	local gui: Instance? = nil
	local stop = Vide.mount(function()
		gui = ScalingRoot({
			name = "Title",
			zIndex = Theme.zIndex.title,
			TitleView({
				phase = phase,
				dark = dark,
				onPlay = Opening.press,
			}),
		})
		return gui
	end, Players.LocalPlayer:WaitForChild("PlayerGui"))
	-- Unmounting stops it but leaves the ScreenGui behind.
	unmount = function()
		stop()
		if gui then
			gui:Destroy()
		end
	end
	RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 1, function()
		local ok, message = pcall(step :: () -> ...any)
		if not ok then
			warn(`[Deepbelt] title: {message}`)
			finish("error")
		end
	end)
	task.spawn(function()
		RunService.PreRender:Wait()
		timings.drawnAt = time()
	end)
	task.spawn(function()
		local ok, message = pcall(watch :: () -> ...any)
		if not ok then
			warn(`[Deepbelt] title: {message}`)
			finish("error")
		end
	end)
end

-- Shows the title, unless tooling or the HUD's demo asked not to. Call it before anything else on the client.
function Opening.start()
	addDebugCommands()
	local isDemo = RunService:IsStudio() and workspace:GetAttribute("UiDemo") ~= nil
	if isDemo or workspace:GetAttribute(SKIP_ATTRIBUTE) == true then
		finished = true
		state = Flow.skip(state, os.clock(), "tooling")
		phase("playing")
		return
	end
	state = Flow.new(os.clock())
	local ok, message = pcall(begin :: () -> ...any)
	if not ok then
		warn(`[Deepbelt] title: {message}`)
		finish("error")
	end
end

return Opening
