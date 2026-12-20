--!strict
--# selene: allow(mixed_table)
-- A list that scrolls, inside a rounded box, kept clean at every edge: what scrolls is clipped to a rectangle set in
-- from the box's edges far enough that its corners stay inside the box's rounded ones, the scroll bar runs inside that
-- rectangle only (never past a rounded corner, top or bottom), and the contents keep clear of the bar instead of
-- running under it. Use it for every list that scrolls in a window or a panel.
--   ScrollBox { radius = 20, fill = Theme.fills.panelDeep, Size = ..., frame = { Name = "Grid" }, children... }
-- Children go in the ScrollingFrame; `frame` holds more of its properties, such as a Vide action to keep hold of it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local New = require("../New")
local Props = require("../Props")
local Shape = require("./Shape")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)

-- How tall a fade is, in design pixels.
local FADE = 22

export type Props = {
	-- The box's corner radius. Use the radius of the window around it when the box has no fill of its own and sits in
	-- that window's corner.
	radius: number,
	-- Its own fill and outline. Without a fill, it draws nothing of its own.
	fill: Theme.Fill?,
	stroke: number?,
	-- The scroll bar.
	thickness: number?,
	barColor: Color3?,
	-- More properties for the ScrollingFrame.
	frame: { [any]: any }?,
	-- The colours behind the box at its top and bottom edges, for the fades there that show while there is more to
	-- scroll to that way, so that a row cut off there fades out rather than ending in a hard line.
	fade: { top: Color3, bottom: Color3 }?,
	[any]: any,
}

local ScrollBox = {}

-- How far in from the box's edges what scrolls is clipped, so that the corners of the clip lie inside a rounded corner
-- of `radius`: a corner at (inset, inset) from the edges is inside the rounding when 2 * (radius - inset)^2 <= radius^2,
-- which holds from 0.3 * radius. Never less than `least`.
function ScrollBox.inset(radius: number, least: number?): number
	return math.max(math.ceil(radius * 0.3), least or 4)
end

function ScrollBox.View(props: Props): any
	local radius = props.radius
	local inset = ScrollBox.inset(radius)
	local frame: { [any]: any } = {
		Name = "Scroll",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(inset, inset),
		Size = UDim2.new(1, -inset * 2, 1, -inset * 2),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = props.thickness or 6,
		ScrollBarImageColor3 = props.barColor or Theme.colors.muted,
		-- The contents keep clear of the bar when there is one.
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		Selectable = false,
		Props.children(props),
	}
	-- Whether there is more above and below what shows.
	local above, below = Vide.source(false), Vide.source(false)
	table.insert(
		frame,
		Vide.action(function(instance: Instance)
			local scroller = instance :: ScrollingFrame
			local function measure()
				local top = scroller.CanvasPosition.Y
				above(top > 2)
				below(top + scroller.AbsoluteWindowSize.Y < scroller.AbsoluteCanvasSize.Y - 2)
			end
			for _, property in { "CanvasPosition", "AbsoluteWindowSize", "AbsoluteCanvasSize" } do
				scroller:GetPropertyChangedSignal(property):Connect(measure)
			end
			task.defer(measure)
		end)
	)
	local extra: { [any]: any } = props.frame or {}
	for key, value in extra do
		if type(key) == "number" then
			table.insert(frame, value)
		else
			frame[key] = value
		end
	end
	local fill = props.fill
	local fade = props.fade
	local function fadeAt(bottom: boolean, shown: () -> boolean): any
		if fade == nil then
			return nil
		end
		return New("Frame")({
			Name = if bottom then "FadeBottom" else "FadeTop",
			AnchorPoint = Vector2.new(0, if bottom then 1 else 0),
			Position = UDim2.new(0, inset, if bottom then 1 else 0, if bottom then -inset else inset),
			-- Clear of the scroll bar.
			Size = UDim2.new(1, -inset * 2 - (props.thickness or 6) - 2, 0, FADE),
			BackgroundColor3 = if bottom then fade.bottom else fade.top,
			BorderSizePixel = 0,
			ZIndex = 5,
			Visible = shown,
			New("UIGradient")({
				Rotation = if bottom then 90 else 270,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(1, 0),
				}),
			}),
		})
	end
	return New("Frame")(Props.forward(props, {
		Name = "ScrollBox",
		BackgroundColor3 = Theme.colors.white,
		BackgroundTransparency = if fill then 0 else 1,
		Shape.corner(radius),
		if fill then Shape.fill(fill) else nil,
		if fill then Shape.outline(props.stroke or Theme.stroke.medium) else nil,
		New("ScrollingFrame")(frame),
		fadeAt(false, above),
		fadeAt(true, below),
	}))
end

return ScrollBox
