--!strict
-- Signs over the things that take the player or their items to another floor. Over the lift pad on the player's floor,
-- a button for each floor next to it ("Up to Layer 1", "Down to Layer 3") rides there when tapped. Over the pad on the
-- Top Level, a button rides home. Each Item Lift says, as plain words that are no button, where it sends items, or that
-- its far end can't take any more.
--
-- Signs are part of the world: whatever stands in front of one hides it, and a machine's status badge always wins over
-- a sign, both in what is drawn on top and in where it goes when the two would overlap on the screen (see WorldLabels).
-- So a sign never sits across a machine and reads as that machine's label. While a camera scene plays there are none, and
-- the buttons over a pad, which can't be used while the HUD is put away, fade out with it for a rare find too.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Colors = require(script.Parent.Parent.factory.Colors)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Layout = require(script.Parent.Parent.factory.Layout)
local Orders = require(script.Parent.Parent.build.Orders)
local Ports = require(script.Parent.Parent.build.Ports)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../ui/Theme")
local Trace = require(script.Parent.Parent.guide.Trace)
local TouchRule = require("../ui/TouchRule")
local Travel = require(script.Parent.Parent.play.Travel)
local Viewport = require("../ui/Viewport")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local WorldLabels = require("../ui/WorldLabels")
local FrameProbe = require("../FrameProbe")

local Signs = {}

local LOOK_SECONDS = 1
local REACH_STUDS = 110
-- Closer than this, a sign would fill the screen, and whoever is that close has found what it marks.
local NEAR_STUDS = 14
local PAD_HEIGHT = 7
local LIFT_HEIGHT = 9
-- A sign beside an Item Lift's tube rather than across it: this far to the side, in studs, from its middle.
local LIFT_SIDE_STUDS = 2.4
local SIGN_STUDS = Vector2.new(9, 1.6)
local BLOCKED_COLOR = Color3.fromHex("#ff4d5e")
-- The buttons over a pad: like the HUD's blue buttons, so they read as something to press.
local BUTTON_COLOR = Color3.fromHex("#1c84ff")
local BUTTON_RING = Color3.fromHex("#5fd8ff")
local BUTTON_GAP_STUDS = 0.4
-- The most each button is drawn, in design pixels high: big enough to tap, and no bigger however close.
local BUTTON_MOST_PIXELS = 40
-- The same on a phone, where that would be too small for a thumb: 44 points on the smallest one, with a little over.
local BUTTON_PHONE_PIXELS = 50
-- And the least by touch while the player is near the pad, in pixels: a little over what a thumb needs.
local BUTTON_THUMB_PIXELS = TouchRule.LEAST + 1
-- How high over the Top Level's pad its button is.
local RIM_PAD_HEIGHT = 6
local RIM_PAD = "RimSpawn"
-- How long a pad's buttons take to fade out when the HUD is put away, and to come back with it.
local PAD_FADE_SECONDS = 0.18
-- A button's floor that means home.
local HOME = -1

type Sign = { anchor: Attachment, gui: BillboardGui, words: TextLabel, back: Frame }
-- The buttons over a pad, and the floor each rides to.
type PadSign = {
	anchor: Attachment,
	gui: BillboardGui,
	list: UIListLayout,
	buttons: { TextButton },
	strokes: { UIStroke },
	floors: { number },
	count: number,
	-- Whether there is anywhere to ride to from here.
	isWanted: boolean,
	-- The most each is drawn, in design pixels high.
	most: number,
	-- Whether they are big enough for a thumb.
	touch: boolean,
}

local folder: Folder
local signs: { Sign } = {}
local padSign: PadSign? = nil
local rimPad: BasePart? = nil
local lookedAt = -math.huge
-- Whether a camera scene has them all down.
local isHidden = false
-- How much of a pad's buttons shows, from 0 to 1.
local padSeen = 1

-- The dark outline its words are read by, on the button's bright blue and straight over the world alike.
local function outlined(words: TextLabel | TextButton): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Outline"
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Color = Theme.colors.ink
	stroke.Thickness = 2
	stroke.Parent = words
	return stroke
end

local function newSign(): Sign
	local anchor = Instance.new("Attachment")
	anchor.Name = "Sign"
	anchor.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Name = "Sign"
	gui.LightInfluence = 0
	gui.MaxDistance = REACH_STUDS
	gui.ResetOnSpawn = false
	gui.Adornee = anchor
	-- In the world, not over it: a machine in front of a sign hides it, so a sign is never read as that machine's.
	gui.AlwaysOnTop = false
	local back = Instance.new("Frame")
	back.Name = "Back"
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromHex("#2a1440")
	back.BackgroundTransparency = 0.1
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = back
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Ring"
	stroke.Thickness = 3
	stroke.Parent = back
	back.Parent = gui
	local words = Instance.new("TextLabel")
	words.Name = "Words"
	words.BackgroundTransparency = 1
	words.FontFace = Theme.fonts.display
	words.TextColor3 = Color3.new(1, 1, 1)
	words.TextScaled = true
	words.Position = UDim2.fromScale(0.06, 0.12)
	words.Size = UDim2.fromScale(0.88, 0.76)
	outlined(words)
	words.Parent = back
	gui.Parent = folder
	WorldLabels.add(gui, SIGN_STUDS.X, SIGN_STUDS.Y, WorldLabels.SIGN)
	return { anchor = anchor, gui = gui, words = words, back = back }
end

-- An Item Lift's sign, beside its tube: words in its colour, with no pill around them, so it isn't taken for a button.
local function show(index: number, at: Vector3, text: string, color: Color3)
	local sign = signs[index] or newSign()
	signs[index] = sign
	sign.anchor.WorldPosition = at
	sign.gui.StudsOffset = Vector3.new(LIFT_SIDE_STUDS, 0, 0)
	WorldLabels.setBase(sign.gui, Vector2.new(0.5, 0))
	if sign.words.Text ~= text then
		sign.words.Text = text
	end
	sign.back.BackgroundTransparency = 1
	(sign.back:FindFirstChild("Ring") :: UIStroke).Enabled = false
	sign.words.TextColor3 = color
	local camera = workspace.CurrentCamera
	sign.gui.Enabled = camera == nil or (camera.CFrame.Position - at).Magnitude > NEAR_STUDS
end

local function ride(floor: number)
	if floor == HOME then
		Travel.home()
		return
	end
	Travel.go(floor)
end

local function newPadSign(): PadSign
	local anchor = Instance.new("Attachment")
	anchor.Name = "PadSign"
	anchor.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Name = "PadSign"
	gui.LightInfluence = 0
	gui.MaxDistance = REACH_STUDS
	gui.ResetOnSpawn = false
	gui.Adornee = anchor
	-- Like the Item Lifts' signs, hidden by what stands in front of it.
	gui.AlwaysOnTop = false
	gui.Active = true
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.Parent = gui
	local made: PadSign = {
		anchor = anchor,
		gui = gui,
		list = list,
		buttons = {},
		strokes = {},
		floors = {},
		count = 0,
		isWanted = false,
		most = 0,
		touch = false,
	}
	for index = 1, 2 do
		local button = Instance.new("TextButton")
		button.Name = `Ride{index}`
		button.LayoutOrder = index
		button.AutoButtonColor = true
		button.BackgroundColor3 = BUTTON_COLOR
		button.FontFace = Theme.fonts.display
		button.TextColor3 = Color3.new(1, 1, 1)
		button.TextScaled = true
		button.Text = ""
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = button
		local ring = Instance.new("UIStroke")
		ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		ring.Color = BUTTON_RING
		ring.Thickness = 3
		ring.Parent = button
		table.insert(made.strokes, ring)
		table.insert(made.strokes, outlined(button))
		local padding = Instance.new("UIPadding")
		padding.PaddingTop = UDim.new(0.14, 0)
		padding.PaddingBottom = UDim.new(0.14, 0)
		padding.PaddingLeft = UDim.new(0.06, 0)
		padding.PaddingRight = UDim.new(0.06, 0)
		padding.Parent = button
		button.Activated:Connect(function()
			local floor = made.floors[index]
			-- A press while the camera is at a find only brings it back.
			if floor and not Store.hudAway() then
				ride(floor)
			end
		end)
		button.Parent = gui
		table.insert(made.buttons, button)
	end
	-- Buttons in a BillboardGui only take clicks and taps from under PlayerGui.
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	WorldLabels.add(gui, SIGN_STUDS.X, SIGN_STUDS.Y, WorldLabels.SIGN)
	return made
end

-- Draws a pad's buttons as far as they have faded, and not at all once they have gone.
local function drawPad()
	local sign = padSign
	if sign == nil then
		return
	end
	sign.gui.Enabled = sign.isWanted and padSeen > 0
	local clear = 1 - padSeen
	if sign.buttons[1].TextTransparency == clear then
		return
	end
	for _, button in sign.buttons do
		button.BackgroundTransparency = clear
		button.TextTransparency = clear
	end
	for _, stroke in sign.strokes do
		stroke.Transparency = clear
	end
end

-- The buttons over a pad: a floor and its words for each. None hides them.
local function showPad(at: Vector3?, rides: { { floor: number, text: string } })
	if at == nil or #rides == 0 then
		if padSign then
			padSign.isWanted = false
		end
		return
	end
	local sign = padSign or newPadSign()
	padSign = sign
	sign.anchor.WorldPosition = at
	local high = SIGN_STUDS.Y * #rides + BUTTON_GAP_STUDS * (#rides - 1)
	local most = if Viewport.compact() then BUTTON_PHONE_PIXELS else BUTTON_MOST_PIXELS
	local touch = Store.inputMode() == "touch"
	if sign.count ~= #rides or sign.most ~= most or sign.touch ~= touch then
		sign.count, sign.most, sign.touch = #rides, most, touch
		WorldLabels.resize(sign.gui, SIGN_STUDS.X, high)
		-- By touch the gap between two counts as well, so that each of them is as tall as a thumb needs.
		WorldLabels.setRows(sign.gui, if touch then high / SIGN_STUDS.Y else #rides, most)
		WorldLabels.button(sign.gui, if touch then BUTTON_THUMB_PIXELS else nil)
		sign.list.Padding = UDim.new(BUTTON_GAP_STUDS / high, 0)
	end
	for index, button in sign.buttons do
		local entry = rides[index]
		button.Visible = entry ~= nil
		button.Size = UDim2.fromScale(1, SIGN_STUDS.Y / high)
		sign.floors[index] = if entry then entry.floor else nil :: any
		if entry and button.Text ~= entry.text then
			button.Text = entry.text
		end
	end
	sign.isWanted = true
end

-- Where the button over the Top Level's pad goes.
local function rimPadTop(): Vector3?
	if rimPad == nil or rimPad.Parent == nil then
		local found = workspace:FindFirstChild(RIM_PAD, true)
		rimPad = if found and found:IsA("BasePart") then found else nil
	end
	return if rimPad then rimPad.Position + Vector3.yAxis * RIM_PAD_HEIGHT else nil
end

-- Takes every sign down.
local function hide()
	showPad(nil, {})
	for _, sign in signs do
		sign.gui.Enabled = false
	end
end

local function look()
	local shown = 0
	local plotIndex = SimClient.localPlot()
	local deepest = Store.deepestFloor()
	local here = Store.currentFloor()
	if plotIndex and Travel.onRim() then
		-- Up here the floors' pads are under the deck. The Top Level's pad rides home.
		showPad(rimPadTop(), { { floor = HOME, text = Strings.travel.homePad } })
	elseif plotIndex and deepest >= 2 and here >= 1 and here <= deepest then
		-- Only the pad on the player's floor, which offers the floors next to it: the others can't be seen from it.
		local x, z = WorldConfig.rectCentre(WorldConfig.LIFT_PAD)
		local rides = {}
		if here > 1 then
			table.insert(rides, { floor = here - 1, text = Text.fill(Strings.travel.upTo, { layer = here - 1 }) })
		end
		if here < deepest then
			table.insert(rides, { floor = here + 1, text = Text.fill(Strings.travel.downTo, { layer = here + 1 }) })
		end
		showPad(WorldConfig.cellToWorld(plotIndex, here, x, z).Position + Vector3.yAxis * PAD_HEIGHT, rides)
	else
		showPad(nil, {})
	end

	local preview = plotIndex and Orders.preview()
	if plotIndex and preview then
		preview:each(function(building)
			if Ports.kindOf(preview.layout, building) ~= "lift" then
				return
			end
			local far = Layout.liftFloor(building :: any)
			if building.floor ~= here and far ~= here then
				return
			end
			local isBlocked = not Trace.follow(preview, building).taken
			local text, color
			if isBlocked then
				text, color = Strings.travel.blocked, BLOCKED_COLOR
			elseif building.floor == here then
				local template = if far < here then Strings.travel.upTo else Strings.travel.downTo
				text, color = Text.fill(template, { layer = far }), Colors.of("#ffd23d")
			else
				return
			end
			local width, depth = Kinds.size(building.typeId, building.rot)
			local middle =
				WorldConfig.cellToWorld(plotIndex, here, building.x + (width - 1) / 2, building.z + (depth - 1) / 2)
			shown += 1
			show(shown, middle.Position + Vector3.yAxis * LIFT_HEIGHT, text, color)
		end)
	end

	for i = shown + 1, #signs do
		signs[i].gui.Enabled = false
	end
end

function Signs.start()
	folder = Instance.new("Folder")
	folder.Name = "Signs"
	folder.Parent = workspace
	RunService.Heartbeat:Connect(FrameProbe.wrap("world.Signs", function(dt: number)
		if Store.cinematic() then
			if not isHidden then
				isHidden = true
				padSeen = 0
				hide()
				drawPad()
			end
			return
		end
		local now = os.clock()
		if isHidden or now - lookedAt >= LOOK_SECONDS then
			isHidden = false
			lookedAt = now
			look()
		end
		local step = dt / PAD_FADE_SECONDS
		padSeen = math.clamp(padSeen + (if Store.hudAway() then -step else step), 0, 1)
		drawPad()
	end))
end

return Signs
