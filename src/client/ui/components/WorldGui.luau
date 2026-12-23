--!strict
--# selene: allow(mixed_table)
-- Something that floats over a place in the world, under the rest of the UI unless `order` says otherwise.
--   WorldGui { name = "BuildTip", at = function() return Vector3.zero end, children... }

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local New = require("../New")
local Props = require("../Props")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local FrameProbe = require("../../FrameProbe")

export type Props = {
	name: string,
	-- Read each frame.
	at: () -> Vector3,
	-- Its draw order among the ScreenGuis: Theme.zIndex.world when left out.
	order: (number | () -> number)?,
	[any]: any,
}

return function(props: Props): any
	-- No bigger than a point. The children go round it.
	local point: Frame = New("Frame")({
		Name = "Point",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 0),
		Props.children(props),
	})
	Vide.cleanup(RunService.PreRender:Connect(FrameProbe.wrap("ui.components.WorldGui", function()
		local at = workspace.CurrentCamera:WorldToViewportPoint(props.at())
		point.Position = UDim2.fromOffset(at.X, at.Y)
		point.Visible = at.Z > 0
	end)))
	return New("ScreenGui")({
		Name = props.name,
		DisplayOrder = props.order or Theme.zIndex.world,
		ResetOnSpawn = false,
		-- So that its pixels are the camera's, which stop short of a notch.
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		Enabled = if props.Enabled == nil then true else props.Enabled,
		point,
	})
end
