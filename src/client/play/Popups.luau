--!strict
-- Words and numbers that pop up in the world, rise and fade. A tally is one that adds up: more of the same while it's
-- still up counts on it, rather than piling another on top.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Comfort = require("../state/Comfort")
local Theme = require("../ui/Theme")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local Popups = {}

-- The most there can be at once. Any more aren't shown.
local MOST = 14
local SECONDS = 0.95
local RISE_STUDS = 3.2
-- How far to the side they may start, so that they don't cover each other.
local SCATTER_STUDS = 1.5
-- The most of the screen's height that one may fill, however near the camera it is.
local MOST_OF_SCREEN = 0.06
-- Further than this from the camera, or on another floor, nothing is shown.
local REACH_STUDS = 150

local GROW = TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local RISE = TweenInfo.new(SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FADE = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, SECONDS - 0.3)
-- For the big ones, which stay longer.
local LONG_SECONDS = 2.4
local LONG_RISE = TweenInfo.new(LONG_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local LONG_FADE = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, LONG_SECONDS - 0.4)

local host: BasePart? = nil
local count = 0

-- The tallies still up, by their key.
type Tally = { total: number, label: TextLabel, stroke: UIStroke, endsAt: number }
local tallies: { [string]: Tally } = {}

local function hostPart(): BasePart
	local known = host
	if known and known.Parent then
		return known
	end
	local part = Instance.new("Part")
	part.Name = "Popups"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.one
	part.CFrame = CFrame.identity
	part.Parent = workspace
	host = part
	return part
end

local function isSeen(camera: Camera, position: Vector3): boolean
	local from = camera.CFrame.Position
	return (position - from).Magnitude < REACH_STUDS
		and WorldConfig.layerOfY(position.Y) == WorldConfig.layerOfY(from.Y)
end

-- Shows `text` at a place. `size` is its height in studs, and `most` the most of the screen's height it may fill. A
-- `long` one stays up longer. A `kept` one is taken down by whoever asked for it, and doesn't wander to the side.
-- Returns its words, if it's shown.
local function show(
	position: Vector3,
	text: string,
	color: Color3,
	size: number?,
	most: number?,
	long: boolean?,
	kept: boolean?
): (TextLabel?, UIStroke?, Attachment?)
	local camera = workspace.CurrentCamera
	if count >= MOST or camera == nil or not isSeen(camera, position) then
		return nil, nil, nil
	end
	count += 1
	local away = (position - camera.CFrame.Position).Magnitude
	local screen = 2 * away * math.tan(math.rad(camera.FieldOfView / 2))
	local height = math.min(size or 2.2, screen * (most or MOST_OF_SCREEN))
	local aside = if kept then 0 else (math.random() - 0.5) * 2 * SCATTER_STUDS

	local attachment = Instance.new("Attachment")
	attachment.Position = position

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(height * 10, height)
	gui.LightInfluence = 0
	gui.StudsOffset = Vector3.new(aside, 0, 0)
	gui.AlwaysOnTop = true
	gui.Parent = attachment

	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Theme.fonts.display
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.colors.ink
	stroke.Thickness = 3
	stroke.Parent = label

	attachment.Parent = hostPart()
	TweenService:Create(label, if long then LONG_FADE else FADE, { TextTransparency = 1 }):Play()
	TweenService:Create(stroke, if long then LONG_FADE else FADE, { Transparency = 1 }):Play()
	if not Comfort.still() then
		label.Size = UDim2.fromScale(0.4, 0.4)
		TweenService:Create(label, GROW, { Size = UDim2.fromScale(1, 1) }):Play()
		local rise = if long then LONG_RISE else RISE
		TweenService:Create(gui, rise, { StudsOffset = Vector3.new(aside, RISE_STUDS, 0) }):Play()
	end
	if not kept then
		task.delay((if long then LONG_SECONDS else SECONDS) + 0.05, function()
			count -= 1
			attachment:Destroy()
		end)
	end
	return label, stroke, attachment
end

function Popups.show(position: Vector3, text: string, color: Color3, size: number?, most: number?, long: boolean?)
	show(position, text, color, size, most, long)
end

-- Adds `amount` to the tally under `key` at a place, and shows the total as `format` words it. While one is up, more
-- of the same count on it and keep it up, with a little pop, instead of piling up on top of each other.
function Popups.tally(key: string, position: Vector3, amount: number, format: (number) -> string, color: Color3)
	local now = os.clock()
	local known = tallies[key]
	if known and known.endsAt > now and known.label.Parent then
		known.total += amount
		known.endsAt = now + SECONDS
		local label, stroke = known.label, known.stroke
		label.Text = format(known.total)
		label.TextTransparency = 0
		stroke.Transparency = 0
		TweenService:Create(label, FADE, { TextTransparency = 1 }):Play()
		TweenService:Create(stroke, FADE, { Transparency = 1 }):Play()
		if not Comfort.still() then
			label.Size = UDim2.fromScale(1.25, 1.25)
			TweenService:Create(label, GROW, { Size = UDim2.fromScale(1, 1) }):Play()
		end
		return
	end
	local label, stroke, attachment = show(position, format(amount), color, nil, nil, false, true)
	if label == nil or stroke == nil or attachment == nil then
		return
	end
	local tally = { total = amount, label = label, stroke = stroke, endsAt = now + SECONDS }
	tallies[key] = tally
	-- Kept up for as long as more keep coming.
	local function check()
		if os.clock() < tally.endsAt then
			task.delay(tally.endsAt - os.clock() + 0.05, check)
			return
		end
		if tallies[key] == tally then
			tallies[key] = nil
		end
		count -= 1
		attachment:Destroy()
	end
	task.delay(SECONDS + 0.05, check)
end

return Popups
