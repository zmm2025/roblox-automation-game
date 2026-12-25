--!strict
--# selene: allow(mixed_table)
-- A ScreenGui whose children are sized in design pixels; see Scaling. It covers the whole screen inside any notch,
-- Roblox's top bar included: Roblox's own buttons only take the left of that bar, and Viewport.strip says which part is
-- free.
--   ScalingRoot { name = "Hud", zIndex = Theme.zIndex.hud, measure = true, children... }

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local New = require("../New")
local Props = require("../Props")
local Scaling = require("../Scaling")
local Store = require("../../state/Store")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

export type Props = {
	name: string,
	zIndex: number | () -> number,
	-- Whether this one measures the screen for all of them. Exactly one should.
	measure: boolean?,
	[any]: any,
}

-- How much of the top bar Roblox's own buttons take, in pixels, for before GuiService says.
local ROBLOX_BUTTONS = 164

-- The free part of the top bar, as GuiService gives it. It is zero for the first frames, and it changes when Roblox
-- adds or removes a button.
local topbar = Vide.source(GuiService.TopbarInset)
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(function()
	topbar(GuiService.TopbarInset)
end)

local function measure()
	local pretend = Viewport.pretend()
	local size = pretend or Viewport.screen()
	if size.X < 1 or size.Y < 1 then
		return
	end
	local touch = if pretend then Viewport.pretendTouch() else Store.inputMode() == "touch"
	local result = Scaling.compute(size.X, size.Y, touch)
	Viewport.scale(result.scale)
	Viewport.size(size / result.scale)
	Viewport.compact(result.compact)

	local inset = topbar()
	local left, right, height = inset.Min.X, inset.Max.X, inset.Max.Y
	if inset.Height <= 0 or inset.Width <= 0 then
		-- Not known yet, or there is no top bar here.
		height = GuiService:GetGuiInset().Y
		left = if height > 0 then ROBLOX_BUTTONS else 0
		right = size.X
	end
	left = math.clamp(left, 0, size.X)
	right = math.clamp(right, left, size.X)
	local before = Viewport.strip()
	local strip = { left = left / result.scale, right = right / result.scale, height = height / result.scale }
	if before.left ~= strip.left or before.right ~= strip.right or before.height ~= strip.height then
		Viewport.strip(table.freeze(strip))
	end
end

return function(props: Props): any
	if props.measure then
		Vide.effect(measure)
	end
	return New("ScreenGui")({
		Name = props.name,
		DisplayOrder = props.zIndex,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,

		if props.measure then Vide.changed("AbsoluteSize", Viewport.screen) else nil,
		if props.measure
			then Vide.changed("AbsolutePosition", function(at: Vector2)
				-- AbsolutePosition counts from under Roblox's top bar, and the camera's view from the top of the screen.
				Viewport.origin(at + GuiService:GetGuiInset())
			end)
			else nil,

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
