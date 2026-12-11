--!strict
-- Words and numbers that pop up in the world, rise and fade.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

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

local host: BasePart? = nil
local count = 0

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

-- Shows `text` at a place. `size` is its height in studs.
function Popups.show(position: Vector3, text: string, color: Color3, size: number?)
	local camera = workspace.CurrentCamera
	if count >= MOST or camera == nil or not isSeen(camera, position) then
		return
	end
	count += 1
	local away = (position - camera.CFrame.Position).Magnitude
	local screen = 2 * away * math.tan(math.rad(camera.FieldOfView / 2))
	local height = math.min(size or 2.2, screen * MOST_OF_SCREEN)
	local aside = (math.random() - 0.5) * 2 * SCATTER_STUDS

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
	TweenService:Create(label, FADE, { TextTransparency = 1 }):Play()
	TweenService:Create(stroke, FADE, { Transparency = 1 }):Play()
	if not GuiService.ReducedMotionEnabled then
		label.Size = UDim2.fromScale(0.4, 0.4)
		TweenService:Create(label, GROW, { Size = UDim2.fromScale(1, 1) }):Play()
		TweenService:Create(gui, RISE, { StudsOffset = Vector3.new(aside, RISE_STUDS, 0) }):Play()
	end
	task.delay(SECONDS + 0.05, function()
		count -= 1
		attachment:Destroy()
	end)
end

return Popups
