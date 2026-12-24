-- Measures every visible label and icon under the player's GUI, and everything painted there, for `cli.mjs contrast`,
-- which works out what is behind each one and whether it can be seen on that. Runs in the playtest's client. Studio cuts
-- an answer off at 100,000 characters, so it leaves its JSON in pieces in a folder, and returns how many there are.
--
-- Paint is listed in the order it is drawn: a gui with a higher DisplayOrder later, and in each gui a frame, then what is
-- in it by ZIndex. So what is behind something is what came before it at the same spot.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IconAtlas = require(ReplicatedStorage.Shared.content.IconAtlas) :: any

local PIECES = "ContrastMeasured"
local PIECE = 90000
-- Nearer to see-through than this isn't drawn, as far as anyone can tell.
local UNSEEN = 0.97
-- A line of text is about this much taller than its text size.
local LINE = 1.21
-- Coins, Sparks and ore in flight (CoinBurst).
local IN_FLIGHT = { Coins = true, CoinsUnder = true }

type Rect = { number } -- left, top, width, height
type Stop = { any } -- how far along, the colour, how much of it shows

local root = Players.LocalPlayer:WaitForChild("PlayerGui")

local function round(value: number): number
	return math.round(value * 10) / 10
end

local function rounded(rect: Rect): Rect
	return { round(rect[1]), round(rect[2]), round(rect[3]), round(rect[4]) }
end

local function boxOf(object: GuiObject): Rect
	local position, size = object.AbsolutePosition, object.AbsoluteSize
	return { position.X, position.Y, size.X, size.Y }
end

local function meet(a: Rect, b: Rect): Rect
	local left, top = math.max(a[1], b[1]), math.max(a[2], b[2])
	local right, bottom = math.min(a[1] + a[3], b[1] + b[3]), math.min(a[2] + a[4], b[2] + b[4])
	return { left, top, math.max(right - left, 0), math.max(bottom - top, 0) }
end

-- A gradient's stops, tinted by the colour it is on: { how far along, colour, how much of it shows }.
local function stopsOf(gradient: UIGradient, color: Color3): { Stop }
	local colors, fades = gradient.Color.Keypoints, gradient.Transparency.Keypoints
	local function at(points: { any }, time: number, between: (any, any, number) -> any): any
		for index = 2, #points do
			if time <= points[index].Time then
				local a, b = points[index - 1], points[index]
				return between(a.Value, b.Value, (time - a.Time) / math.max(b.Time - a.Time, 1e-6))
			end
		end
		return points[#points].Value
	end
	local times: { [number]: boolean } = {}
	for _, point in colors do
		times[point.Time] = true
	end
	for _, point in fades do
		times[point.Time] = true
	end
	local order = {}
	for time in times do
		table.insert(order, time)
	end
	table.sort(order)
	local stops = {}
	for _, time in order do
		local own = at(colors, time, function(a: Color3, b: Color3, share: number)
			return a:Lerp(b, share)
		end)
		local fade = at(fades, time, function(a: number, b: number, share: number)
			return a + (b - a) * share
		end)
		local tinted = Color3.new(own.R * color.R, own.G * color.G, own.B * color.B)
		table.insert(stops, { round(time * 100) / 100, tinted:ToHex(), math.round((1 - fade) * 100) / 100 })
	end
	return stops
end

local function gradientOf(object: Instance): UIGradient?
	for _, child in object:GetChildren() do
		if child:IsA("UIGradient") and child.Enabled then
			return child
		end
	end
	return nil
end

-- The outline round a label's letters, not one round its box.
local function outlineOf(label: Instance): UIStroke?
	for _, child in label:GetChildren() do
		if
			child:IsA("UIStroke")
			and child.Enabled
			and child.Transparency < UNSEEN
			and child.ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual
		then
			return child
		end
	end
	return nil
end

-- Where a label's letters are: its lines' box, placed by its alignment.
local function glyphRect(label: TextLabel | TextButton, scale: number): Rect
	local x, y, w, h = table.unpack(boxOf(label))
	local padding = label:FindFirstChildOfClass("UIPadding")
	if padding then
		local function pad(value: UDim, of: number): number
			return value.Scale * of + value.Offset * scale
		end
		local left, right = pad(padding.PaddingLeft, w), pad(padding.PaddingRight, w)
		local top, bottom = pad(padding.PaddingTop, h), pad(padding.PaddingBottom, h)
		x, y, w, h = x + left, y + top, w - left - right, h - top - bottom
	end
	-- TextBounds leaves out the UIScales above it.
	local width, height = math.min(label.TextBounds.X * scale, w), math.min(label.TextBounds.Y * scale, h)
	if label.TextXAlignment == Enum.TextXAlignment.Center then
		x += (w - width) / 2
	elseif label.TextXAlignment == Enum.TextXAlignment.Right then
		x += w - width
	end
	if label.TextYAlignment == Enum.TextYAlignment.Center then
		y += (h - height) / 2
	elseif label.TextYAlignment == Enum.TextYAlignment.Bottom then
		y += h - height
	end
	return { x, y, width, height }
end

local function sizeOf(label: TextLabel | TextButton): number
	if not label.TextScaled then
		return label.TextSize
	end
	local lines = #string.split(label.ContentText, "\n")
	local constraint = label:FindFirstChildOfClass("UITextSizeConstraint")
	return math.min(label.TextBounds.Y / lines / LINE, if constraint then constraint.MaxTextSize else 100)
end

-- The art a picture shows, by its place on the sprites, and where on the picture it is drawn.
local function artOf(picture: ImageLabel): (string?, Rect)
	local x, y, w, h = table.unpack(boxOf(picture))
	local side = math.min(w, h)
	x, y = x + (w - side) / 2, y + (h - side) / 2
	for name, entry in IconAtlas do
		local offset = picture.ImageRectOffset
		if entry.image == picture.Image and entry.rectOffset.x == offset.X and entry.rectOffset.y == offset.Y then
			local per = side / entry.rectSize.x
			local content = entry.content
			return name, { x + content.x * per, y + content.y * per, content.width * per, content.height * per }
		end
	end
	return nil, { x, y, side, side }
end

local function isIcon(object: Instance): boolean
	return object:IsA("Frame")
		and object.Name == "Icon"
		and (object:FindFirstChild("Picture") ~= nil or object:FindFirstChild("Outline") ~= nil)
end

local function path(object: Instance): string
	return string.sub(object:GetFullName(), #root:GetFullName() + 2)
end

type Where = {
	scale: number,
	clip: Rect,
	group: number,
	-- Inside an icon, whose letters and shapes are judged as one with it.
	icon: boolean,
	surface: any,
}

local visited = 0

local function walk(object: GuiObject, where: Where)
	visited += 1
	if visited % 1000 == 0 then
		task.wait()
	end
	if not object.Visible or IN_FLIGHT[object.Name] then
		return
	end
	local surface = where.surface
	local scale = where.scale
	for _, child in object:GetChildren() do
		if child:IsA("UIScale") then
			scale *= child.Scale
		end
	end
	local box = boxOf(object)
	local group = where.group
	if object:IsA("CanvasGroup") then
		if object.GroupTransparency > UNSEEN then
			return
		end
		table.insert(surface.groups, { group, 1 - object.GroupTransparency })
		group = #surface.groups
	end

	local corner = object:FindFirstChildOfClass("UICorner")
	local radius = 0
	if corner then
		local short = math.min(box[3], box[4])
		radius = math.min(corner.CornerRadius.Scale * short + corner.CornerRadius.Offset * scale, short / 2)
	end
	local visible = meet(box, where.clip)
	local onScreen = visible[3] > 1 and visible[4] > 1
	local gradient = gradientOf(object)

	local function paint(rect: Rect, color: Color3, opacity: number, more: { [string]: any }?)
		if opacity < 1 - UNSEEN or not onScreen then
			return
		end
		local one: { [string]: any } = more or {}
		one.box = rounded(rect)
		one.clip = rounded(where.clip)
		one.color = color:ToHex()
		one.opacity = math.round(opacity * 100) / 100
		one.group = group
		if math.abs(object.AbsoluteRotation) > 0.1 then
			one.turned = round(object.AbsoluteRotation)
		end
		table.insert(surface.paints, one)
	end

	-- Its own fill.
	if object.BackgroundTransparency < UNSEEN and box[3] > 0 and box[4] > 0 then
		paint(box, object.BackgroundColor3, 1 - object.BackgroundTransparency, {
			radius = if radius > 0 then round(radius) else nil,
			stops = if gradient then stopsOf(gradient, object.BackgroundColor3) else nil,
			angle = if gradient then gradient.Rotation else nil,
		})
	end

	local function item(more: { [string]: any })
		more.path = path(object)
		more.clip = rounded(where.clip)
		more.group = group
		-- How much paint is behind it.
		more.after = #surface.paints
		table.insert(surface.items, more)
		return more
	end

	local own: any = nil
	if isIcon(object) then
		local picture = object:FindFirstChild("Picture")
		if picture and picture:IsA("ImageLabel") then
			local name, drawn = artOf(picture)
			if picture.Visible and picture.ImageTransparency < UNSEEN and onScreen then
				own = item({
					kind = "art",
					name = name,
					tint = picture.ImageColor3:ToHex(),
					opacity = math.round((1 - picture.ImageTransparency) * 100) / 100,
					box = rounded(drawn),
					size = round(object.AbsoluteSize.Y / scale),
				})
			end
		elseif onScreen and box[3] > 0 then
			-- Its shapes on the 100 x 100 canvas they are drawn on.
			local shapes = {}
			local function onCanvas(shape: GuiObject): { [string]: any }
				local s = boxOf(shape)
				return {
					x = round((s[1] + s[3] / 2 - box[1]) / box[3] * 100),
					y = round((s[2] + s[4] / 2 - box[2]) / box[4] * 100),
					width = round(s[3] / box[3] * 100),
					height = round(s[4] / box[4] * 100),
					rotation = round(shape.AbsoluteRotation - object.AbsoluteRotation),
				}
			end
			local fill = object:FindFirstChild("Fill")
			for _, shape in if fill then fill:GetChildren() else {} do
				if shape:IsA("TextLabel") then
					local one = onCanvas(shape)
					one.kind = "text"
					one.height = round(shape.TextSize * scale / box[4] * 100)
					one.color = shape.TextColor3:ToHex()
					table.insert(shapes, one)
				elseif shape:IsA("GuiObject") then
					local one = onCanvas(shape)
					local round_ = shape:FindFirstChildOfClass("UICorner")
					one.corner = if round_ then round_.CornerRadius.Scale else 0
					local line = shape:FindFirstChildWhichIsA("UIStroke", true)
					if shape.BackgroundTransparency < UNSEEN then
						one.kind = "box"
						one.color = shape.BackgroundColor3:ToHex()
						table.insert(shapes, one)
					elseif line then
						one.kind = "ring"
						one.thickness = round(line.Thickness * scale / box[3] * 100)
						one.color = line.Color:ToHex()
						table.insert(shapes, one)
					end
				end
			end
			local outline = object:FindFirstChild("Outline")
			local line = if outline then outline:FindFirstChildWhichIsA("UIStroke", true) else nil
			own = item({
				kind = "shapes",
				shapes = shapes,
				outline = if line then round(line.Thickness) else 0,
				opacity = 1,
				box = rounded(box),
				size = round(object.AbsoluteSize.Y / scale),
			})
		end
	elseif (object:IsA("TextLabel") or object:IsA("TextButton")) and not where.icon then
		if
			object.ContentText ~= ""
			and object.TextTransparency < UNSEEN
			-- The title's own shadow, which is there for the words over it.
			and object.Name ~= "Shadow"
			and onScreen
			and object.TextBounds.X > 0
		then
			local outline = outlineOf(object)
			item({
				kind = "text",
				text = string.sub(object.ContentText, 1, 40),
				color = object.TextColor3:ToHex(),
				stops = if gradient then stopsOf(gradient, object.TextColor3) else nil,
				opacity = math.round((1 - object.TextTransparency) * 100) / 100,
				box = rounded(glyphRect(object, scale)),
				size = round(sizeOf(object)),
				stroke = if outline then round(outline.Thickness) else 0,
				strokeColor = if outline then outline.Color:ToHex() else nil,
				strokeOpacity = if outline then math.round((1 - outline.Transparency) * 100) / 100 else nil,
				-- Listed as well as measured: only its own colour is known here.
				rich = if object.RichText and object.Text ~= object.ContentText then true else nil,
			})
		end
	elseif object:IsA("ImageLabel") or object:IsA("ImageButton") then
		if object.Image ~= "" and object.ImageTransparency < UNSEEN then
			local name, drawn = artOf(object :: ImageLabel)
			-- One that is put there without Icon is an icon all the same, or is listed.
			if onScreen and not where.icon then
				own = item({
					kind = "art",
					name = name,
					tint = object.ImageColor3:ToHex(),
					opacity = math.round((1 - object.ImageTransparency) * 100) / 100,
					box = rounded(drawn),
					size = round(object.AbsoluteSize.Y / scale),
				})
			end
			paint(drawn, Color3.new(), 1 - object.ImageTransparency, { picture = true })
		end
	elseif object:IsA("ViewportFrame") then
		paint(box, Color3.new(), 1 - object.ImageTransparency, { picture = true })
	end

	local clip = where.clip
	if object:IsA("ScrollingFrame") and object.ClipsDescendants then
		local window = object.AbsoluteWindowSize
		clip = meet(clip, { box[1], box[2], window.X, window.Y })
	elseif object:IsA("CanvasGroup") or object.ClipsDescendants then
		clip = meet(clip, box)
	end
	local children: { any } = {}
	for index, child in object:GetChildren() do
		if child:IsA("GuiObject") then
			table.insert(children, { child = child, z = child.ZIndex, index = index })
		end
	end
	table.sort(children, function(a, b)
		return if a.z == b.z then a.index < b.index else a.z < b.z
	end)
	for _, one in children do
		walk(one.child, {
			scale = scale,
			clip = clip,
			group = group,
			icon = where.icon or own ~= nil,
			surface = surface,
		})
	end
	if own then
		-- What it draws isn't over it.
		own.upTo = #surface.paints
	end
end

local screenGuis: { any } = {}
local surfaces: { any } = {}
local size = workspace.CurrentCamera.ViewportSize
for index, gui in root:GetChildren() do
	if gui:IsA("LayerCollector") and gui.Enabled then
		table.insert(screenGuis, {
			gui = gui,
			order = if gui:IsA("ScreenGui") then gui.DisplayOrder else -math.huge,
			index = index,
		})
	end
end
table.sort(screenGuis, function(a, b)
	return if a.order == b.order then a.index < b.index else a.order < b.order
end)
local function newSurface(name: string, x: number, y: number): any
	return { name = name, size = { x, y }, paints = {}, items = {}, groups = {} }
end
local screen = newSurface("screen", size.X, size.Y)
for _, one in screenGuis do
	local gui = one.gui
	local surface = screen
	-- The guis on boards in the world are each a surface of their own.
	if not gui:IsA("ScreenGui") then
		surface = newSurface(gui.Name, gui.AbsoluteSize.X, gui.AbsoluteSize.Y)
		table.insert(surfaces, surface)
	end
	local scale = 1
	for _, child in gui:GetChildren() do
		if child:IsA("UIScale") then
			scale *= child.Scale
		end
	end
	-- A screen's own corner can be under the top bar, above 0.
	local clip = if surface == screen
		then { -1000, -1000, size.X + 2000, size.Y + 2000 }
		else { 0, 0, surface.size[1], surface.size[2] }
	local children: { any } = {}
	for index, child in gui:GetChildren() do
		if child:IsA("GuiObject") then
			table.insert(children, { child = child, z = child.ZIndex, index = index })
		end
	end
	table.sort(children, function(a, b)
		return if a.z == b.z then a.index < b.index else a.z < b.z
	end)
	for _, child in children do
		walk(child.child, { scale = scale, clip = clip, group = 0, icon = false, surface = surface })
	end
end
table.insert(surfaces, 1, screen)

local json = HttpService:JSONEncode({ surfaces = surfaces })
local old = ReplicatedStorage:FindFirstChild(PIECES)
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = PIECES
local pieces = 0
for from = 1, #json, PIECE do
	pieces += 1
	local value = Instance.new("StringValue")
	value.Name = tostring(pieces)
	value.Value = string.sub(json, from, from + PIECE - 1)
	value.Parent = folder
end
folder.Parent = ReplicatedStorage
return pieces
