-- Measures what every visible icon and text label under the player's GUI draws, for `cli.mjs align`, which decides
-- which of them should share a centre line. Runs in the playtest's client. Returns JSON.
--
-- It measures what is drawn, not the boxes: an icon drawn from shapes by the union of its shapes' outlines, an icon
-- from the art by where its art is drawn on the sprite (IconAtlas's `content`), and text by its glyphs: the line box
-- from TextBounds, moved by where the font draws its capitals in that box (FONT_CENTRE).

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
	local box = boxOf(object)
	return box.w > 1 and box.h > 1 and box.x + box.w > 0 and box.y + box.h > 0 and box.x < screen.X and box.y < screen.Y
end

-- A shape of an icon drawn from shapes: its box turned, with rounded corners, and its outline outside.
local function shapeRect(frame: GuiObject, scale: number): Rect
	local box = boxOf(frame)
	local corner = frame:FindFirstChildOfClass("UICorner")
	local short = math.min(box.w, box.h)
	local radius = if corner then math.min(corner.CornerRadius.Scale * short + corner.CornerRadius.Offset, short / 2) else 0
	local stroke = frame:FindFirstChildOfClass("UIStroke")
	local outline = if stroke and stroke.BorderStrokePosition ~= Enum.BorderStrokePosition.Inner
		then stroke.Thickness * scale
		else 0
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
	if isIcon(object) and shown(object :: GuiObject) then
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

return HttpService:JSONEncode({ screen = { x = screen.X, y = screen.Y }, items = items, containers = order })
