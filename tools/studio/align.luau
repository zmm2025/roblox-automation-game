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
-- edge counts only there; the sides count always. The lists are put back where they were. The outline round
-- what a gamepad has selected is left out: Roblox draws that one whole, whatever its button is in. An outline can also be
-- painted over, by the fade at the end of a list that sits in a window: that is looked for at both ends as well.
--
-- A word or an icon that draws past the edge of the button, card or panel it is on is found too, without its outline.
-- One that is meant to stand over an edge is tagged in the code (ui/components/OverEdge), and so is a frame of icons
-- that are meant to lie over each other, which share no centre lines (ui/components/Heap).
--
-- A count badge or a keycap stands over the edge of its button, so it can reach the next one: one that something beside
-- it is painted over is found too. So are two buttons that stand so close that their outlines touch.

local CollectionService = game:GetService("CollectionService")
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
	return rect(math.min(a.x, b.x), math.min(a.y, b.y), math.max(a.x + a.w, b.x + b.w), math.max(a.y + a.h, b.y + b.h))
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

-- How round its corners are drawn.
local function radiusOf(frame: GuiObject, scale: number): number
	local corner = frame:FindFirstChildOfClass("UICorner")
	if corner == nil then
		return 0
	end
	local box = boxOf(frame)
	local short = math.min(box.w, box.h)
	return math.min(corner.CornerRadius.Scale * short + corner.CornerRadius.Offset * scale, short / 2)
end

-- A shape: its box turned, with rounded corners, and its outline outside.
local function shapeRect(frame: GuiObject, scale: number): Rect
	local box = boxOf(frame)
	local radius = radiusOf(frame, scale)
	local outline = outside(frame:FindFirstChildOfClass("UIStroke")) * scale
	local angle = math.rad(frame.AbsoluteRotation)
	local cos, sin = math.abs(math.cos(angle)), math.abs(math.sin(angle))
	local halfW, halfH = box.w / 2 - radius, box.h / 2 - radius
	local reachX = cos * halfW + sin * halfH + radius + outline
	local reachY = sin * halfW + cos * halfH + radius + outline
	local x, y = box.x + box.w / 2, box.y + box.h / 2
	return rect(x - reachX, y - reachY, x + reachX, y + reachY)
end

-- Where a text label's glyphs are: its lines' box placed by its alignment, moved by where the font draws capitals.
local function glyphRect(label: TextLabel | TextButton): Rect
	local box = boxOf(label)
	local scale = scaleOf(label)
	local padding = label:FindFirstChildOfClass("UIPadding")
	if padding then
		local function pad(value: UDim, of: number): number
			return value.Scale * of + value.Offset * scale
		end
		local left, right = pad(padding.PaddingLeft, box.w), pad(padding.PaddingRight, box.w)
		local top, bottom = pad(padding.PaddingTop, box.h), pad(padding.PaddingBottom, box.h)
		box = { x = box.x + left, y = box.y + top, w = box.w - left - right, h = box.h - top - bottom }
	end
	-- TextBounds is in screen pixels: the UIScales above the label are in it already.
	local width, height = label.TextBounds.X, label.TextBounds.Y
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

-- Where an icon draws: the union of its shapes, or where its art is on its sprite. `bare` leaves out the outline of one
-- drawn from shapes; the art's is part of it.
local function iconRect(icon: GuiObject, bare: boolean?): Rect?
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
	for _, shape in (if bare then fill else outline):GetChildren() do
		if shape:IsA("GuiObject") and not shape:IsA("TextLabel") then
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

-- Tags a frame whose icons are meant to lie over each other: the same name as in ui/components/Heap.
local HEAP = "Heap"

local containers: { [Instance]: any } = {}
local order: { any } = {}
local items = 0
-- The same, with their Instances.
local measuredItems: { { object: GuiObject, isIcon: boolean, drawn: Rect } } = {}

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
		-- Its path is its container's, then this: see `read` in align.mjs.
		item.name = object.Name
		item.box = boxOf(object :: GuiObject)
		local anchor = (object :: GuiObject).AnchorPoint
		item.anchor = { x = anchor.X, y = anchor.Y }
		local container = containers[parent]
		if not container then
			local inner = if parent:IsA("GuiObject")
				then boxOf(parent)
				else { x = 0, y = 0, w = screen.X, h = screen.Y }
			local padding = parent:FindFirstChildOfClass("UIPadding")
			if padding and parent:IsA("GuiObject") then
				local scale = scaleOf(parent)
				local function pad(value: UDim, of: number): number
					return value.Scale * of + value.Offset * scale
				end
				local left, right = pad(padding.PaddingLeft, inner.w), pad(padding.PaddingRight, inner.w)
				local top, bottom = pad(padding.PaddingTop, inner.h), pad(padding.PaddingBottom, inner.h)
				inner =
					{ x = inner.x + left, y = inner.y + top, w = inner.w - left - right, h = inner.h - top - bottom }
			end
			container = {
				path = path(parent),
				box = inner,
				items = {},
				heap = if CollectionService:HasTag(parent, HEAP) then true else nil,
			}
			containers[parent] = container
			table.insert(order, container)
		end
		table.insert(container.items, item)
		items += 1
		table.insert(measuredItems, { object = object :: GuiObject, isIcon = item.kind == "icon", drawn = item.drawn })
	end
end

-- Lines in a frame of their own, beside an icon: a frame that draws nothing itself, with one label, or a list of them,
-- in it. Its parent gets them as one thing, so that the icon can be compared with them wherever they sit.
local function linesIn(frame: Instance): any
	if not frame:IsA("Frame") or isIcon(frame) or not shown(frame) then
		return nil
	end
	if frame.BackgroundTransparency < 0.95 or frame:FindFirstChildOfClass("UIStroke") then
		return nil
	end
	local list = frame:FindFirstChildOfClass("UIListLayout")
	local drawn: Rect? = nil
	local labels, first = 0, nil :: any
	for at, container in containers do
		if at ~= frame and not at:IsDescendantOf(frame) then
			continue
		end
		for _, item in container.items do
			drawn = union(drawn, item.drawn)
			if item.kind == "text" then
				labels += 1
				first = first or item
			end
		end
	end
	if labels == 0 or (list == nil and labels > 1) then
		return nil
	end
	for _, inside in frame:GetDescendants() do
		if inside:IsA("GuiButton") then
			return nil
		elseif
			inside:IsA("Frame")
			and inside.BackgroundTransparency < 0.95
			and not insideIcon(inside)
			and not isIcon(inside)
			and shown(inside)
		then
			drawn = union(drawn, shapeRect(inside, scaleOf(inside)))
		end
	end
	return {
		kind = "lines",
		name = frame.Name,
		drawn = drawn,
		box = boxOf(frame),
		alignX = if list then alignment(list.HorizontalAlignment) else first.alignX,
		alignY = if list then alignment(list.VerticalAlignment) else first.alignY,
	}
end

for parent, container in containers do
	local hasIcon = false
	for _, item in container.items do
		hasIcon = hasIcon or item.kind == "icon"
	end
	if hasIcon then
		for _, child in parent:GetChildren() do
			local lines = linesIn(child)
			if lines then
				container.lines = container.lines or {}
				table.insert(container.lines, lines)
			end
		end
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

-- A line's box is taller than its letters, by about this much of it above and below.
local INK_SLACK = 0.12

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
		-- Only its ink.
		local slack = text.h * INK_SLACK
		return swollen(
			object,
			rect(text.x - by, text.y + slack - by, text.x + text.w + by, text.y + text.h - slack + by)
		)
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
		return { x = position.X, y = position.Y, w = window.X, h = window.Y }, {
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
-- By the outline, what clips it and the edge: rows often share a name, so a path won't do.
local seenCuts: { [Instance]: { [Instance]: { [string]: any } } } = {}
local outlines: { [Instance]: boolean } = {}

local function addCut(outline: Instance, name: string, at: Instance, edge: string, by: number)
	local byClip = seenCuts[outline] or {}
	seenCuts[outline] = byClip
	local byEdge = byClip[at] or {}
	byClip[at] = byEdge
	local cut = byEdge[edge]
	if cut then
		cut.past = math.max(cut.past, by)
	else
		cut = { path = name, clip = path(at), edge = edge, past = by }
		byEdge[edge] = cut
		table.insert(cuts, cut)
	end
end

local function findCuts()
	local found: { any } = {}
	for index, stroke in root:QueryDescendants("UIStroke") do
		if index % 500 == 0 then
			task.wait()
		end
		local stroked = stroke :: UIStroke
		local covers = if drawnAtAll(stroked) then outlineRect(stroked) else nil
		if covers then
			local object = stroked.Parent :: GuiObject
			table.insert(found, { outline = stroked, object = object, covers = covers, name = path(object) })
		end
	end
	for _, one in found do
		local covers: Rect = one.covers
		local at: Instance? = one.object.Parent
		while at and at ~= root do
			local clip, edges = clipOf(at)
			if clip and edges then
				outlines[one.outline] = true
				local past = {
					left = clip.x - covers.x,
					top = clip.y - covers.y,
					right = covers.x + covers.w - clip.x - clip.w,
					bottom = covers.y + covers.h - clip.y - clip.h,
				}
				for edge, by in past do
					if by > 0 and (edges :: any)[edge] then
						addCut(one.outline, one.name, at, edge, by)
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

-- How far a rectangle's furthest corner is outside a box with rounded corners, 0 when it is all inside.
local function outOf(inner: Rect, box: Rect, radius: number): number
	local most = 0
	for _, x in { inner.x, inner.x + inner.w } do
		for _, y in { inner.y, inner.y + inner.h } do
			local dx = math.max(box.x + radius - x, x - (box.x + box.w - radius), 0)
			local dy = math.max(box.y + radius - y, y - (box.y + box.h - radius), 0)
			most = math.max(most, math.sqrt(dx * dx + dy * dy) - radius)
		end
	end
	return most
end

-- Whether `a` is drawn over `b`, neither being inside the other: by the ZIndex of the two that hold them where they part
-- ways, and then by which comes later.
local function drawnOver(a: Instance, b: Instance): boolean
	local from = a
	while from.Parent and not b:IsDescendantOf(from.Parent) do
		from = from.Parent
	end
	local parent = from.Parent :: Instance
	local to = b
	while to.Parent and to.Parent ~= parent do
		to = to.Parent
	end
	local first = if from:IsA("GuiObject") then from.ZIndex else 1
	local second = if to:IsA("GuiObject") then to.ZIndex else 1
	if first ~= second then
		return first > second
	end
	local siblings = parent:GetChildren()
	return (table.find(siblings, from) or 0) > (table.find(siblings, to) or 0)
end

-- The fades at the ends of the lists (ScrollBox) that are painted over an outline: that of a window they are in, whose
-- inside they must keep to, or of anything else in the nearest window that isn't in the list.
local covered: { any } = {}
local seenFades: { [Instance]: { [Instance]: any } } = {}
local fades: { [Instance]: boolean } = {}

local function findCovered()
	for _, object in root:QueryDescendants("Frame") do
		if (object.Name ~= "FadeTop" and object.Name ~= "FadeBottom") or not drawnAtAll(object) then
			continue
		end
		local fade, box = object :: GuiObject, object.Parent :: Instance
		local drawn = boxOf(fade)
		fades[fade] = true
		local function add(over: GuiObject, by: number)
			if by <= 0 then
				return
			end
			local byOver = seenFades[fade] or {}
			seenFades[fade] = byOver
			if byOver[over] then
				byOver[over].past = math.max(byOver[over].past, by)
			else
				byOver[over] = { path = path(fade), over = path(over), past = by }
				table.insert(covered, byOver[over])
			end
		end
		local window: Instance? = nil
		local at: Instance? = box
		while at and at ~= root do
			local stroke = at:FindFirstChildOfClass("UIStroke")
			if at:IsA("GuiObject") and stroke and outlineRect(stroke) then
				window = window or (if at ~= box then at else nil)
				add(at, outOf(drawn, boxOf(at), radiusOf(at, scaleOf(at))))
			end
			at = at.Parent
		end
		if window == nil then
			continue
		end
		for _, stroke in window:QueryDescendants("UIStroke") do
			local other = stroke.Parent :: Instance
			if other == box or other:IsDescendantOf(box) or box:IsDescendantOf(other) or not drawnAtAll(stroke) then
				continue
			end
			local covers = outlineRect(stroke :: UIStroke)
			if covers and drawnOver(fade, other) then
				-- How far one reaches into the other.
				add(
					other :: GuiObject,
					math.min(
						drawn.x + drawn.w - covers.x,
						covers.x + covers.w - drawn.x,
						drawn.y + drawn.h - covers.y,
						covers.y + covers.h - drawn.y
					)
				)
			end
		end
	end
end

-- Whether something is a button, a card or a panel: it paints a background, or has an outline round it.
local function isSurface(object: Instance): boolean
	if not object:IsA("GuiObject") or isIcon(object) then
		return false
	end
	if object.BackgroundTransparency < 0.95 then
		return true
	end
	-- On a label or a button of text, an outline goes round the letters unless it says otherwise.
	local hasText = object:IsA("TextLabel") or object:IsA("TextButton")
	for _, child in object:GetChildren() do
		if child:IsA("UIStroke") and child.Enabled and child.Transparency < 0.95 then
			if not hasText or child.ApplyStrokeMode == Enum.ApplyStrokeMode.Border then
				return true
			end
		end
	end
	return false
end

-- Badges and keycaps that something is painted over ----------------------------------------------------------------

-- What ui/components/Badge and KeyHint are called.
local ON_TOP: { [string]: boolean } = { Badge = true, KeyHint = true }

local buried: { any } = {}
local onTop = 0

local function findBuried()
	for _, gui in root:GetChildren() do
		if not gui:IsA("ScreenGui") or not gui.Enabled then
			continue
		end
		local badges, others = {}, {}
		for index, object in gui:QueryDescendants("GuiObject") do
			if index % 500 == 0 then
				task.wait()
			end
			if ON_TOP[object.Name] and shown(object :: GuiObject) and boxOf(object :: GuiObject).w > 4 then
				table.insert(badges, object :: GuiObject)
			end
			if isSurface(object) and shown(object :: GuiObject) then
				table.insert(others, object :: GuiObject)
			end
		end
		for _, badge in badges do
			onTop += 1
			local drawn = shapeRect(badge, scaleOf(badge))
			-- One for each badge: the one that hides the most of it.
			local worst: any = nil
			for _, other in others do
				if other == badge or other:IsDescendantOf(badge) or badge:IsDescendantOf(other) then
					continue
				end
				local over = shapeRect(other, scaleOf(other))
				local across = math.min(drawn.x + drawn.w, over.x + over.w) - math.max(drawn.x, over.x)
				local down = math.min(drawn.y + drawn.h, over.y + over.h) - math.max(drawn.y, over.y)
				-- What hides all of it is a window or a card over the whole HUD there, not a neighbour.
				local isHidden = across >= drawn.w - 0.5 and down >= drawn.h - 0.5
				local by = math.min(across, down)
				if by > 0 and not isHidden and (worst == nil or by > worst.past) and drawnOver(other, badge) then
					worst = { path = path(badge), over = path(other), past = by }
				end
			end
			if worst then
				table.insert(buried, worst)
			end
		end
	end
end

-- Buttons whose outlines touch ------------------------------------------------------------------------------------

-- Two that reach further into each other than this lie in different layers, such as a window over the HUD.
local LAYERED = 12

local crowded: { any } = {}
local buttons = 0

-- A button at rest, with its outline: ui/components/Pressable draws that round its lip, which is as big as the button but
-- for the moment it breathes or swells under the pointer.
local function buttonRect(button: GuiObject): Rect?
	for _, lip in button:QueryDescendants("Frame") do
		local stroke = lip.Name == "Lip" and lip:FindFirstChildOfClass("UIStroke")
		if stroke then
			local box, by = boxOf(button), outside(stroke) * scaleOf(button)
			return rect(box.x - by, box.y - by, box.x + box.w + by, box.y + box.h + by)
		end
	end
	return nil
end

local function findCrowded()
	for _, gui in root:GetChildren() do
		if not gui:IsA("ScreenGui") or not gui.Enabled then
			continue
		end
		local all: { { button: GuiObject, box: Rect } } = {}
		for _, button in gui:QueryDescendants("TextButton") do
			local box = if shown(button :: GuiObject) then buttonRect(button :: GuiObject) else nil
			if box and box.w > 8 then
				table.insert(all, { button = button :: GuiObject, box = box })
			end
		end
		buttons += #all
		for index, one in all do
			for other = index + 1, #all do
				local two = all[other]
				if one.button:IsDescendantOf(two.button) or two.button:IsDescendantOf(one.button) then
					continue
				end
				-- How far apart they are, across or down; less than nothing where they reach into each other both ways.
				local across = math.max(one.box.x, two.box.x) - math.min(one.box.x + one.box.w, two.box.x + two.box.w)
				local down = math.max(one.box.y, two.box.y) - math.min(one.box.y + one.box.h, two.box.y + two.box.h)
				local apart = math.max(across, down)
				-- Only near ones: align.mjs decides.
				if apart < 4 and apart > -LAYERED then
					table.insert(crowded, { path = path(one.button), beside = path(two.button), apart = apart })
				end
			end
		end
	end
end

-- Past the edge of what it is on -----------------------------------------------------------------------------------

-- Tags what is meant to stand over an edge: the same name as in ui/components/OverEdge.
local OVER_EDGE = "OverEdge"

-- A surface's box, with the lip under a button's face.
local function surfaceRect(surface: GuiObject): Rect
	local box = boxOf(surface)
	local lip = if surface.Name == "Face" and surface.Parent then surface.Parent:FindFirstChild("Lip") else nil
	return if lip and lip:IsA("GuiObject") then union(box, boxOf(lip)) else box
end

local spills: { any } = {}
local onSurfaces = 0

local function findSpill(object: GuiObject, drawn: Rect)
	local seen = drawn
	local at: Instance? = object
	while at and at ~= root do
		if CollectionService:HasTag(at, OVER_EDGE) then
			return
		end
		if isSurface(at) then
			local surface = at :: GuiObject
			-- What is turned has no level edges to be past.
			if math.abs(surface.AbsoluteRotation) > 0.1 then
				return
			end
			onSurfaces += 1
			local box = surfaceRect(surface)
			-- Only what reaches an edge at all: the rest would make the result too long. align.mjs decides.
			if
				seen.x < box.x
				or seen.y < box.y
				or seen.x + seen.w > box.x + box.w
				or seen.y + seen.h > box.y + box.h
			then
				table.insert(spills, { path = path(object), on = path(surface), ink = seen, box = box })
			end
			return
		end
		-- Only what a list or anything else that clips shows of it.
		local clip = clipOf(at)
		if clip then
			local left, top = math.max(seen.x, clip.x), math.max(seen.y, clip.y)
			local right = math.min(seen.x + seen.w, clip.x + clip.w)
			local bottom = math.min(seen.y + seen.h, clip.y + clip.h)
			if right <= left or bottom <= top then
				return
			end
			seen = rect(left, top, right, bottom)
		end
		at = at.Parent
	end
end

for _, one in measuredItems do
	local drawn: Rect? = one.drawn
	if one.isIcon then
		drawn = iconRect(one.object, true)
	else
		local slack = one.drawn.h * INK_SLACK
		drawn = { x = one.drawn.x, y = one.drawn.y + slack, w = one.drawn.w, h = one.drawn.h - 2 * slack }
	end
	if drawn then
		findSpill(one.object, drawn)
	end
end

findBuried()
findCrowded()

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
findCovered()
scrollAll(function(list)
	return (list.AbsoluteCanvasSize - list.AbsoluteWindowSize):Max(Vector2.zero)
end)
findCuts()
findCovered()
scrollAll(function(_, was)
	return was
end)
local measured, scrolled, faded = 0, 0, 0
for _ in outlines do
	measured += 1
end
for _ in lists do
	scrolled += 1
end
for _ in fades do
	faded += 1
end

-- Studio cuts a result off at 100,000 characters, so numbers go to a hundredth of a pixel.
local function rounded(value: any): any
	if type(value) == "number" then
		return math.round(value * 100) / 100
	elseif type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in value do
		copy[key] = rounded(inner)
	end
	return copy
end

return HttpService:JSONEncode(rounded({
	screen = { x = screen.X, y = screen.Y },
	items = items,
	containers = order,
	outlines = { measured = measured, lists = scrolled, cuts = cuts, fades = faded, covered = covered },
	spills = { measured = onSurfaces, found = spills },
	badges = { measured = onTop, buried = buried },
	buttons = { measured = buttons, crowded = crowded },
}))
