--!strict
-- Words that jump up from somewhere in the world and fade away.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Theme = require("../ui/Theme")
local Viewport = require("../ui/Viewport")
local FrameProbe = require("../FrameProbe")

local Popups = {}

local SECONDS = 1.1
local RISE_STUDS = 4
local POP = TweenInfo.new(0.22, Enum.EasingStyle.Back)
local FADE_SECONDS = 0.3

local gui: ScreenGui? = nil

local function screen(): ScreenGui
	if gui then
		return gui
	end
	local made = Instance.new("ScreenGui")
	made.Name = "Popups"
	made.DisplayOrder = Theme.zIndex.world
	made.ResetOnSpawn = false
	made.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	made.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = made
	return made
end

-- `big` is for something worth celebrating.
function Popups.show(text: string, at: Vector3, color: Color3, big: boolean?)
	local size = (if big then 48 else 32) * Viewport.scale()
	local label = Instance.new("TextLabel")
	label.Name = "Popup"
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromOffset(400 * Viewport.scale(), size * 2)
	label.FontFace = Theme.fonts.display
	label.TextSize = size
	label.TextColor3 = color
	label.Text = text
	label.Parent = screen()
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.colors.ink
	stroke.Thickness = size / 10
	stroke.Parent = label
	local scale = Instance.new("UIScale")
	scale.Scale = 0.3
	scale.Parent = label
	TweenService:Create(scale, POP, { Scale = 1 }):Play()

	local startedAt = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.PreRender:Connect(FrameProbe.wrap("build.Popups", function()
		local t = (os.clock() - startedAt) / SECONDS
		if t >= 1 then
			connection:Disconnect()
			label:Destroy()
			return
		end
		local risen = at + Vector3.yAxis * RISE_STUDS * (1 - (1 - t) ^ 2)
		local point = workspace.CurrentCamera:WorldToViewportPoint(risen)
		label.Position = UDim2.fromOffset(point.X, point.Y)
		label.Visible = point.Z > 0
		local fade = math.clamp(1 + (t - 1) * SECONDS / FADE_SECONDS, 0, 1)
		label.TextTransparency = fade
		stroke.Transparency = fade
	end))
end

return Popups
