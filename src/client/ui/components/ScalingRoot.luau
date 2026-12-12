--!strict
--# selene: allow(mixed_table)
-- A ScreenGui whose children are sized in design pixels; see Scaling. It stays inside Roblox's safe area, clear of the
-- top bar and any notch.
--   ScalingRoot { name = "Hud", zIndex = Theme.zIndex.hud, measure = true, children... }

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local New = require("../New")
local Props = require("../Props")
local Scaling = require("../Scaling")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

export type Props = {
	name: string,
	zIndex: number | () -> number,
	-- Whether this one measures the screen for all of them. Exactly one should.
	measure: boolean?,
	[any]: any,
}

local function measure()
	local size = Viewport.pretend() or Viewport.screen()
	if size.X < 1 or size.Y < 1 then
		return
	end
	local result = Scaling.compute(size.X, size.Y)
	Viewport.scale(result.scale)
	Viewport.size(size / result.scale)
	Viewport.compact(result.compact)
end

return function(props: Props): any
	if props.measure then
		Vide.effect(measure)
	end
	return New("ScreenGui")({
		Name = props.name,
		DisplayOrder = props.zIndex,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,

		if props.measure then Vide.changed("AbsoluteSize", Viewport.screen) else nil,

		New("Frame")({
			Name = "Root",
			BackgroundTransparency = 1,
			Size = function()
				local pretend = Viewport.pretend()
				if pretend then
					return UDim2.fromOffset(pretend.X / Viewport.scale(), pretend.Y / Viewport.scale())
				end
				return UDim2.fromScale(1 / Viewport.scale(), 1 / Viewport.scale())
			end,
			New("UIScale")({
				Scale = function()
					return Viewport.scale()
				end,
			}),
			Props.children(props),
		}),
	})
end
