--!strict
-- Words that jump up from somewhere in the world and fade away.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Theme = require("../ui/Theme")
local Viewport = require("../ui/Viewport")

local Popups = {}

local SECONDS = 1.1
local RISE_STUDS = 4
local POP = TweenInfo.new(0.22, Enum.EasingStyle.Back)
local FADE_SECONDS = 0.3

-- `big` is for something worth celebrating.
function Popups.show(text: string, at: Vector3, color: Color3, big: boolean?)
	local size = (if big then 48 else 32) * Viewport.scale()
	local anchor = Instance.new("Attachment")
	anchor.Name = "Popup"
	anchor.Parent = workspace.Terrain
	anchor.WorldPosition = at

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(400 * Viewport.scale(), size * 2)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Adornee = anchor
	gui.Parent = anchor

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Theme.fonts.display
	label.TextSize = size
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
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
	connection = RunService.PreRender:Connect(function()
		local t = (os.clock() - startedAt) / SECONDS
		if t >= 1 then
			connection:Disconnect()
			anchor:Destroy()
			return
		end
		gui.StudsOffsetWorldSpace = Vector3.new(0, RISE_STUDS * (1 - (1 - t) ^ 2), 0)
		local fade = math.clamp(1 + (t - 1) * SECONDS / FADE_SECONDS, 0, 1)
		label.TextTransparency = fade
		stroke.Transparency = fade
	end)
end

return Popups
