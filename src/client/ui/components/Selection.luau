--!strict
--# selene: allow(mixed_table)
-- The gold outline drawn round a button while a gamepad has it selected. Goes in the button's children:
--   New "TextButton" { ..., Selection(14) }
-- Roblox draws it at the size it is given, whatever UIScales the button is in, so it is resized for the button's scale
-- each time it is selected (SelectionOutline.scale). Roblox draws it over everything else in its ScreenGui, and nothing
-- the button is in cuts it off, so a list needs no room for it.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local New = require("../New")
local SelectionOutline = require("../SelectionOutline")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)

local function scaleOf(object: Instance): number
	local scale = 1
	local at: Instance? = object
	while at and (at:IsA("GuiObject") or at:IsA("LayerCollector")) do
		local own = at:FindFirstChildOfClass("UIScale")
		if own then
			scale *= own.Scale
		end
		at = at.Parent
	end
	return scale
end

-- `radius` is the button's. With `inside`, it is drawn just inside the button's edge, for one with no room round it.
return function(radius: number, inside: boolean?): any
	local gap = if inside then -SelectionOutline.THICKNESS else SelectionOutline.GAP
	local scale = Vide.source(1)
	local image: Frame = New("Frame")({
		Name = "Selection",
		BackgroundTransparency = 1,
		Position = function()
			return UDim2.fromOffset(-gap * scale(), -gap * scale())
		end,
		Size = function()
			return UDim2.new(1, gap * 2 * scale(), 1, gap * 2 * scale())
		end,
		New("UICorner")({
			CornerRadius = function()
				return UDim.new(0, math.max(radius + gap, 0) * scale())
			end,
		}),
		New("UIStroke")({
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Theme.colors.gold,
			Thickness = function()
				return SelectionOutline.THICKNESS * scale()
			end,
		}),
	})
	return Vide.action(function(instance: Instance)
		local button = instance :: GuiButton
		button.SelectionImageObject = image
		local function measure()
			if GuiService.SelectedObject == button then
				scale(SelectionOutline.scale(scaleOf(button)))
			end
		end
		local connections = {
			button.SelectionGained:Connect(measure),
			-- Its window grows as it opens.
			button:GetPropertyChangedSignal("AbsoluteSize"):Connect(measure),
		}
		-- They refer to the button, so while they are connected it is never let go of (see Tooltip).
		Vide.cleanup(function()
			for _, connection in connections do
				connection:Disconnect()
			end
		end)
	end)
end
