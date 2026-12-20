--!strict
--# selene: allow(mixed_table)
-- A list that scrolls, inside a rounded box, kept clean at every edge: what scrolls is clipped to a rectangle set in
-- from the box's edges far enough that its corners stay inside the box's rounded ones, the scroll bar runs inside that
-- rectangle only (never past a rounded corner, top or bottom), and the contents keep clear of the bar instead of
-- running under it. Use it for every list that scrolls in a window or a panel.
--   ScrollBox { radius = 20, fill = Theme.fills.panelDeep, Size = ..., frame = { Name = "Grid" }, children... }
-- Children go in the ScrollingFrame; `frame` holds more of its properties, such as a Vide action to keep hold of it.

local New = require("../New")
local Props = require("../Props")
local Shape = require("./Shape")
local Theme = require("../Theme")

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
	local extra: { [any]: any } = props.frame or {}
	for key, value in extra do
		if type(key) == "number" then
			table.insert(frame, value)
		else
			frame[key] = value
		end
	end
	local fill = props.fill
	return New("Frame")(Props.forward(props, {
		Name = "ScrollBox",
		BackgroundColor3 = Theme.colors.white,
		BackgroundTransparency = if fill then 0 else 1,
		Shape.corner(radius),
		if fill then Shape.fill(fill) else nil,
		if fill then Shape.outline(props.stroke or Theme.stroke.medium) else nil,
		New("ScrollingFrame")(frame),
	}))
end

return ScrollBox
