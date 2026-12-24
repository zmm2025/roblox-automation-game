--!strict
--# selene: allow(mixed_table)
-- A list that scrolls, inside a rounded box, kept clean at every edge: what scrolls is clipped to a rectangle set in
-- from the box's edges far enough that its corners stay inside the box's rounded ones, the scroll bar runs inside that
-- rectangle only (never past a rounded corner, top or bottom), and the contents keep clear of the bar instead of
-- running under it. Nothing a row draws outside itself, such as its outline, is cut off at a side, or at either end when
-- the list is scrolled there: ScrollFit sees to that. Every list that scrolls is made with it, which
-- scripts/ui-clips.mjs checks.
--   ScrollBox.View({ radius = 20, fill = Theme.fills.panelDeep, Size = ..., frame = { Name = "Grid" }, children... })
-- Children go in the ScrollingFrame; `frame` holds more of its properties, such as a Vide action to keep hold of it.
-- Padding for the rows goes in `pad`, never in a UIPadding of the caller's, which would take away the room for outlines.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local New = require("../New")
local Props = require("../Props")
local ScrollFit = require("../ScrollFit")
local Shape = require("./Shape")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)

-- How tall a fade is, in design pixels.
local FADE = 22

export type Props = {
	-- The box's corner radius. Use the radius of the window around it when the box has no fill of its own and sits in
	-- that window's corner, and 0 for a square box clear of any corner.
	radius: number,
	-- How far in the rows start on each side, from the inset that `radius` asks for: none when left out.
	pad: ScrollFit.SomeSides?,
	-- How far outside itself a row may draw on each side, when not ScrollFit.BLEED. Give less only where nothing with an
	-- outline that swells reaches that side.
	bleed: ScrollFit.SomeSides?,
	-- Scrolls sideways, with the bar along the bottom.
	sideways: boolean?,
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

-- How far in from the box's edges its contents go: see ScrollFit.
ScrollBox.inset = ScrollFit.inset

function ScrollBox.View(props: Props): any
	local radius = props.radius
	local thickness = props.thickness or 6
	local sideways = props.sideways == true
	local fit = ScrollFit.place({
		radius = radius,
		pad = props.pad,
		bleed = props.bleed,
		filled = props.fill ~= nil,
		sideways = sideways,
	})
	local clip, pad = fit.clip, fit.pad
	local automatic = if sideways then Enum.AutomaticSize.X else Enum.AutomaticSize.Y
	local frame: { [any]: any } = {
		Name = "Scroll",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(clip.left, clip.top),
		Size = UDim2.new(1, -clip.left - clip.right, 1, -clip.top - clip.bottom),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = automatic,
		ScrollingDirection = if sideways then Enum.ScrollingDirection.X else Enum.ScrollingDirection.Y,
		ScrollBarThickness = thickness,
		ScrollBarImageColor3 = props.barColor or Theme.colors.muted,
		-- The contents keep clear of the bar when there is one.
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		HorizontalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		Selectable = false,
		New("UIPadding")({
			PaddingLeft = UDim.new(0, pad.left),
			PaddingTop = UDim.new(0, pad.top),
			PaddingRight = UDim.new(0, pad.right),
			PaddingBottom = UDim.new(0, pad.bottom),
		}),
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
			local connections: { RBXScriptConnection } = {}
			for _, property in { "CanvasPosition", "AbsoluteWindowSize", "AbsoluteCanvasSize" } do
				table.insert(connections, scroller:GetPropertyChangedSignal(property):Connect(measure))
			end
			-- They refer to the list, so while they are connected it is never let go of (see Tooltip).
			Vide.cleanup(function()
				for _, connection in connections do
					connection:Disconnect()
				end
			end)
			task.defer(measure)
			task.defer(function()
				local paddings = 0
				for _, child in scroller:GetChildren() do
					paddings += if child:IsA("UIPadding") then 1 else 0
				end
				if paddings > 1 then
					error(`{scroller:GetFullName()} has a UIPadding of its own. Give ScrollBox its padding in "pad".`)
				end
			end)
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
	-- As wide as the clip, but inside the rounded corners of a box with a fill.
	local fadeLeft = if fill then math.max(clip.left, ScrollBox.inset(radius)) else clip.left
	local function fadeAt(bottom: boolean, shown: () -> boolean): any
		if fade == nil then
			return nil
		end
		return New("Frame")({
			Name = if bottom then "FadeBottom" else "FadeTop",
			AnchorPoint = Vector2.new(0, if bottom then 1 else 0),
			Position = UDim2.new(0, fadeLeft, if bottom then 1 else 0, if bottom then -clip.bottom else clip.top),
			-- Clear of the scroll bar.
			Size = UDim2.new(1, -fadeLeft - clip.right - thickness - 2, 0, FADE),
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
		-- clip: ScrollFit leaves the room.
		New("ScrollingFrame")(frame),
		fadeAt(false, above),
		fadeAt(true, below),
	}))
end

return ScrollBox
