-- Measures what every visible icon and text label under the player's GUI draws, for `cli.mjs align`, which decides
-- which of them should share a centre line, and finds every outline that something it is in cuts off. Runs in the
-- playtest's client. Returns JSON.
--
-- It measures what is drawn, not the boxes: an icon drawn from shapes by the union of its shapes' outlines, an icon
-- from the art by where its art is drawn on the sprite (IconAtlas's `content`), and text by its glyphs: the line box
-- from TextBounds, moved by where the font draws its capitals in that box (FONT_CENTRE).
--
-- An outline is cut off when it passes the edge of a list that scrolls, a CanvasGroup or anything else that clips. A
-- list cuts rows at its ends while it is part way, so each list is scrolled to its start and to its end, and an end's
-- edge counts only there; the sides count always. The lists are put back where they were.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IconAtlas = require(ReplicatedStorage.Shared.content.IconAtlas) :: any

-- How far below the middle of a line of text the middle of its capitals is drawn, as a share of the line's height, by
-- font family. From each font's own metrics, with the line as tall as its ascender and descender: Fredoka One
-- (ascender 974, descender 236, capitals 733 of 1000) draws them 0.0025 em low, Builder Sans (980, 280, 700) dead
-- centre. Both are well under a pixel, so Label needs no correction.
local FONT_CENTRE: { [string]: number } = { FredokaOne = 0.0025 / 1.21, BuilderSans = 0 }

local root = Players.LocalPlayer:WaitForChild("PlayerGui")
local screen = workspace.CurrentCamera.ViewportSize

type Rect = { x: number, y: number, w: number, h: number }

local function rect(left: number, top: number, right: number, bottom: number): Rect
	return { x = left, y = top, w = right - left, h = bottom - top }
end

local function boxOf(object: GuiObject): Rect
	local position, size = object.AbsolutePosition, object.AbsoluteSize
	return { x = position.X, y = position.Y, w = size.X, h = size.Y }
end

local function union(a: Rect?, b: Rect): Rect
	if not a then
		return b
	end
	return rect(
		math.min(a.x, b.x),
		math.min(a.y, b.y),
		math.max(a.x + a.w, b.x + b.w),
		math.max(a.y + a.h, b.y + b.h)
	)
end

-- What every UIScale above it (and on it) multiplies its size by.
local function scaleOf(object: Instance): number
	local scale = 1
	local at: Instance? = object
	while at and at ~= root do
		local uiScale = at:FindFirstChildOfClass("UIScale")
		if uiScale then
			scale *= uiScale.Scale
		end
		at = at.Parent
	end
	return scale
end

local function onScreen(box: Rect): boolean
	return box.w > 1 and box.h > 1 and box.x + box.w > 0 and box.y + box.h > 0 and box.x < screen.X and box.y < screen.Y
end

-- Whether it, and everything it's in, is shown, and it's at least partly on the screen.
local function shown(object: GuiObject): boolean
	local at: Instance? = object
	while at and at ~= root do
		if at:IsA("GuiObject") and not at.Visible then
			return false
		end
		if at:IsA("LayerCollector") and not at.Enabled then
			return false
		end
		if at:IsA("CanvasGroup") and at.GroupTransparency > 0.95 then
			return false
		end
		at = at.Parent
	end
	return onScreen(boxOf(object))
end

-- Whether what it is in is on the screen too. Roblox stops working out where things are once a list has scrolled them
-- away, so a label there can still say it is where it was.
local function placed(object: GuiObject): boolean
	local parent = object.Parent
	return parent == nil or not parent:IsA("GuiObject") or onScreen(boxOf(parent))
end

-- How far outside its shape an outline draws, before any UIScale.
local function outside(stroke: UIStroke?): number
	if stroke == nil or stroke.BorderStrokePosition == Enum.BorderStrokePosition.Inner then
		return 0
	end
	return if stroke.BorderStrokePosition == Enum.BorderStrokePosition.Center
		then stroke.Thickness / 2
		else stroke.Thickness
end

-- A shape: its box turned, with rounded corners, and its outline outside.
local function shapeRect(frame: GuiObject, scale: number): Rect
	local box = boxOf(frame)
	local corner = frame:FindFirstChildOfClass("UICorner")
	local short = math.min(box.w, box.h)
	local radius = if corner then math.min(corner.CornerRadius.Scale * short + corner.CornerRadius.Offset, short / 2) else 0
	local outline = outside(frame:FindFirstChildOfClass("UIStroke")) * scale
	local angle = math.rad(frame.AbsoluteRotation)
	local cos, sin = math.abs(math.cos(angle)), math.abs(math.sin(angle))
	local halfW, halfH = box.w / 2 - radius, box.h / 2 - radius
	local reachX = cos * halfW + sin * halfH + radius + outline
	local reachY = sin * halfW + cos * halfH + radius + outline
	local x, y = box.x + box.w / 2, box.y + box.h / 2
	return rect(x - reachX, y - reachY, x + reachX, y + reachY)
end

local function textScale(label: TextLabel | TextButton): number
	-- TextBounds leaves out the UIScales above it.
	return scaleOf(label)
end

-- Where a text label's glyphs are: its lines' box placed by its alignment, moved by where the font draws capitals.
local function glyphRect(label: TextLabel | TextButton): Rect
	local box = boxOf(label)
	local scale = textScale(label)
	local padding = label:FindFirstChildOfClass("UIPadding")
	if padding then
		local function pad(value: UDim, of: number): number
			return value.Scale * of + value.Offset * scale
		end
		local left, right = pad(padding.PaddingLeft, box.w), pad(padding.PaddingRight, box.w)
		local top, bottom = pad(padding.PaddingTop, box.h), pad(padding.PaddingBottom, box.h)
		box = { x = box.x + left, y = box.y + top, w = box.w - left - right, h = box.h - top - bottom }
	end
	local width, height = label.TextBounds.X * scale, label.TextBounds.Y * scale
	local x = if label.TextXAlignment == Enum.TextXAlignment.Left
		then box.x
		elseif label.TextXAlignment == Enum.TextXAlignment.Right then box.x + box.w - width
		else box.x + (box.w - width) / 2
	local y = if label.TextYAlignment == Enum.TextYAlignment.Top
		then box.y
		elseif label.TextYAlignment == Enum.TextYAlignment.Bottom then box.y + box.h - height
		else box.y + (box.h - height) / 2
	local family = string.match(label.FontFace.Family, "([%w_]+)%.json$") or label.FontFace.Family
	local lineHeight = height / math.max(1, #string.split(label.ContentText, "\n"))
	y += (FONT_CENTRE[family] or 0) * lineHeight
	return { x = x, y = y, w = width, h = height }
end

-- Where an icon draws: the union of its shapes, or where its art is on its sprite.
local function iconRect(icon: GuiObject): Rect?
	local picture = icon:FindFirstChild("Picture")
	if picture and picture:IsA("ImageLabel") then
		local box = boxOf(picture)
		local side = math.min(box.w, box.h)
		local left, top = box.x + (box.w - side) / 2, box.y + (box.h - side) / 2
		for _, entry in IconAtlas do
			local offset = entry.rectOffset
			if
				entry.image == picture.Image
				and offset.x == picture.ImageRectOffset.X
				and offset.y == picture.ImageRectOffset.Y
			then
				local per = side / entry.rectSize.x
				-- An atlas from before `content` was recorded: the whole square.
				local content = entry.content or { x = 0, y = 0, width = entry.rectSize.x, height = entry.rectSize.y }
				return rect(
					left + content.x * per,
					top + content.y * per,
					left + (content.x + content.width) * per,
					top + (content.y + content.height) * per
				)
			end
		end
		return { x = left, y = top, w = side, h = side }
	end
	local outline, fill = icon:FindFirstChild("Outline"), icon:FindFirstChild("Fill")
	if not outline or not fill then
		return nil
	end
	local scale = scaleOf(icon)
	local drawn: Rect? = nil
	for _, shape in outline:GetChildren() do
		if shape:IsA("GuiObject") then
			drawn = union(drawn, shapeRect(shape, scale))
		end
	end
	for _, glyph in fill:GetChildren() do
		if glyph:IsA("TextLabel") then
			drawn = union(drawn, glyphRect(glyph))
		end
	end
	return drawn
end

local function isIcon(object: Instance): boolean
	return object:IsA("Frame")
		and object.Name == "Icon"
		and (object:FindFirstChild("Picture") ~= nil or object:FindFirstChild("Outline") ~= nil)
end

local function insideIcon(object: Instance): boolean
	local at = object.Parent
	while at and at ~= root do
		if isIcon(at) then
			return true
		end
		at = at.Parent
	end
	return false
end

local function path(object: Instance): string
	return string.sub(object:GetFullName(), #root:GetFullName() + 2)
end

local function alignment(value: EnumItem): string
	return value.Name
end

local containers: { [Instance]: any } = {}
local order: { any } = {}
local items = 0

for index, object in root:GetDescendants() do
	if index % 2000 == 0 then
		task.wait()
	end
	local item: any = nil
	if isIcon(object) and shown(object :: GuiObject) and placed(object :: GuiObject) then
		local drawn = iconRect(object :: GuiObject)
		if drawn then
			item = { kind = "icon", drawn = drawn }
		end
	elseif
		(object:IsA("TextLabel") or object:IsA("TextButton"))
		and object.ContentText ~= ""
		and object.TextTransparency < 0.95
		and object.Name ~= "Shadow"
		and not insideIcon(object)
		and shown(object)
		and placed(object)
	then
		local label = object :: TextLabel
		item = {
			kind = "text",
			drawn = glyphRect(label),
			alignX = alignment(label.TextXAlignment),
			alignY = alignment(label.TextYAlignment),
		}
	end
	if item then
		local parent = object.Parent :: GuiObject
		item.path = path(object)
		item.box = boxOf(object :: GuiObject)
		local anchor = (object :: GuiObject).AnchorPoint
		item.anchor = { x = anchor.X, y = anchor.Y }
		local container = containers[parent]
		if not container then
			local inner = if parent:IsA("GuiObject") then boxOf(parent) else { x = 0, y = 0, w = screen.X, h = screen.Y }
			local padding = parent:FindFirstChildOfClass("UIPadding")
			if padding and parent:IsA("GuiObject") then
				local scale = scaleOf(parent)
				local function pad(value: UDim, of: number): number
					return value.Scale * of + value.Offset * scale
				end
				local left, right = pad(padding.PaddingLeft, inner.w), pad(padding.PaddingRight, inner.w)
				local top, bottom = pad(padding.PaddingTop, inner.h), pad(padding.PaddingBottom, inner.h)
				inner = { x = inner.x + left, y = inner.y + top, w = inner.w - left - right, h = inner.h - top - bottom }
			end
			container = { path = path(parent), box = inner, items = {} }
			containers[parent] = container
			table.insert(order, container)
		end
		table.insert(container.items, item)
		items += 1
	end
end

-- Outlines cut off -------------------------------------------------------------------------------------------------

-- How much a Pressable's face swells under the pointer, and again as it breathes (Pressable's HOVERED).
local SWELL = 1.05

type Edges = { left: boolean, top: boolean, right: boolean, bottom: boolean }

-- Whether it, and everything it's in, is shown, wherever a list has scrolled it to.
local function drawnAtAll(object: Instance): boolean
	local at: Instance? = object
	while at and at ~= root do
		if at:IsA("GuiObject") and not at.Visible then
			return false
		end
		if at:IsA("LayerCollector") and not at.Enabled then
			return false
		end
		if at:IsA("CanvasGroup") and at.GroupTransparency > 0.95 then
			return false
		end
		at = at.Parent
	end
	return true
end

-- A rectangle as big as it gets: with every button it is in swollen under the pointer.
local function swollen(object: GuiObject, from: Rect): Rect
	local grown = from
	local at: Instance? = object
	while at and at ~= root do
		if at:IsA("GuiObject") and (at.Name == "Body" or at.Name == "Breathing") then
			local scale = at:FindFirstChildOfClass("UIScale")
			if scale and scale.Name ~= "Still" and scale.Scale > 0 then
				local by = math.max(SWELL / scale.Scale, 1)
				local box = boxOf(at)
				local x, y = box.x + box.w / 2, box.y + box.h / 2
				grown = {
					x = x + (grown.x - x) * by,
					y = y + (grown.y - y) * by,
					w = grown.w * by,
					h = grown.h * by,
				}
			end
		end
		at = at.Parent
	end
	return grown
end

-- What an outline covers, or nil when it draws nothing outside its shape.
local function outlineRect(stroke: UIStroke): Rect?
	local object = stroke.Parent
	if object == nil or not object:IsA("GuiObject") or not stroke.Enabled or stroke.Transparency > 0.95 then
		return nil
	end
	if outside(stroke) <= 0 or boxOf(object).w <= 1 or boxOf(object).h <= 1 then
		return nil
	end
	local scale = scaleOf(object)
	if
		(object:IsA("TextLabel") or object:IsA("TextButton"))
		and stroke.ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual
	then
		if object.ContentText == "" or object.TextTransparency > 0.95 then
			return nil
		end
		local text, by = glyphRect(object), stroke.Thickness * scale
		-- Only its ink: a line's box is taller than its letters, by about this much above and below.
		local slack = math.min(text.h * 0.12, text.h / 2)
		return swollen(object, rect(text.x - by, text.y + slack - by, text.x + text.w + by, text.y + text.h - slack + by))
	end
	return swollen(object, shapeRect(object, scale))
end

-- What something clips its contents to, and which edges cut for good: all of them, but not an end that a list can
-- still be scrolled to. nil when it doesn't clip.
local function clipOf(at: Instance): (Rect?, Edges?)
	local all: Edges = { left = true, top = true, right = true, bottom = true }
	if at:IsA("SurfaceGui") and at.ClipsDescendants then
		return { x = 0, y = 0, w = at.AbsoluteSize.X, h = at.AbsoluteSize.Y }, all
	elseif not at:IsA("GuiObject") or math.abs(at.AbsoluteRotation) > 0.1 then
		return nil, nil
	elseif at:IsA("ScrollingFrame") and at.ClipsDescendants then
		-- Without its scroll bars, which outlines keep clear of too.
		local position, window = at.AbsolutePosition, at.AbsoluteWindowSize
		local most, now = at.AbsoluteCanvasSize - window, at.CanvasPosition
		return { x = position.X, y = position.Y, w = window.X, h = window.Y },
			{
				left = now.X <= 0.5,
				top = now.Y <= 0.5,
				right = now.X >= most.X - 1,
				bottom = now.Y >= most.Y - 1,
			}
	elseif at:IsA("CanvasGroup") or at.ClipsDescendants then
		return boxOf(at), all
	end
	return nil, nil
end

local cuts: { any } = {}
local seenCuts: { [string]: boolean } = {}
local outlines: { [UIStroke]: boolean } = {}

local function findCuts()
	for index, stroke in root:QueryDescendants("UIStroke") do
		if index % 500 == 0 then
			task.wait()
		end
		local stroked = stroke :: UIStroke
		local covers = if drawnAtAll(stroked) then outlineRect(stroked) else nil
		if covers == nil then
			continue
		end
		local object = stroked.Parent :: GuiObject
		local at: Instance? = object.Parent
		while at and at ~= root do
			local clip, edges = clipOf(at)
			if clip and edges then
				outlines[stroked] = true
				local past = {
					left = clip.x - covers.x,
					top = clip.y - covers.y,
					right = covers.x + covers.w - clip.x - clip.w,
					bottom = covers.y + covers.h - clip.y - clip.h,
				}
				for edge, by in past do
					local key = `{path(object)}|{path(at)}|{edge}`
					if by > 0 and (edges :: any)[edge] and not seenCuts[key] then
						seenCuts[key] = true
						table.insert(cuts, { path = path(object), clip = path(at), edge = edge, past = by })
					end
				end
				-- What is left of it to be cut by anything further out.
				local left, top = math.max(covers.x, clip.x), math.max(covers.y, clip.y)
				local right = math.min(covers.x + covers.w, clip.x + clip.w)
				local bottom = math.min(covers.y + covers.h, clip.y + clip.h)
				if right <= left or bottom <= top then
					break
				end
				covers = rect(left, top, right, bottom)
			end
			at = at.Parent
		end
	end
end

local lists: { [ScrollingFrame]: Vector2 } = {}
for _, object in root:QueryDescendants("ScrollingFrame") do
	if drawnAtAll(object) then
		lists[object :: ScrollingFrame] = (object :: ScrollingFrame).CanvasPosition
	end
end
local function scrollAll(to: (ScrollingFrame, Vector2) -> Vector2)
	for list, was in lists do
		list.CanvasPosition = to(list, was)
	end
	-- For the layout to follow.
	task.wait()
	task.wait()
end
scrollAll(function()
	return Vector2.zero
end)
findCuts()
scrollAll(function(list)
	return (list.AbsoluteCanvasSize - list.AbsoluteWindowSize):Max(Vector2.zero)
end)
findCuts()
scrollAll(function(_, was)
	return was
end)
local measured, scrolled = 0, 0
for _ in outlines do
	measured += 1
end
for _ in lists do
	scrolled += 1
end

return HttpService:JSONEncode({
	screen = { x = screen.X, y = screen.Y },
	items = items,
	containers = order,
	outlines = { measured = measured, lists = scrolled, cuts = cuts },
})
