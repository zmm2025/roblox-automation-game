-- Measures the words and buttons shown inside a pretend phone screen, for `cli.mjs phone`, which decides which of them
-- are too small. Runs in the playtest's client, with WIDTH and HEIGHT put in by the command. Returns JSON, kept short:
-- Studio cuts a long answer off.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local WIDTH, HEIGHT = 0, 0
-- The part of a small button that takes touches round it (ui/components/TouchArea).
local TOUCH_AREA = "TouchArea"

local root = Players.LocalPlayer:WaitForChild("PlayerGui")
local inset = GuiService:GetGuiInset()

type Box = { left: number, top: number, right: number, bottom: number }

local function boxOf(object: GuiObject): Box
	local at, size = object.AbsolutePosition + inset, object.AbsoluteSize
	return { left = at.X, top = at.Y, right = at.X + size.X, bottom = at.Y + size.Y }
end

local function cut(box: Box, by: Box): Box
	return {
		left = math.max(box.left, by.left),
		top = math.max(box.top, by.top),
		right = math.min(box.right, by.right),
		bottom = math.min(box.bottom, by.bottom),
	}
end

-- As it is sent: to a tenth of a point.
local function sent(box: Box): Box
	local short: any = {}
	for side, at in box :: any do
		short[side] = math.round(at * 10) / 10
	end
	return short
end

-- Whether any of it is past an edge. What it is worth saying about the rest, the buttons and words say.
local function overEdge(box: Box): boolean
	return box.left < 0 or box.right > WIDTH or box.bottom > HEIGHT
end

-- What is drawn of something: for words on nothing, only the words, since what they are laid out in can't be seen.
local function drawnBox(object: GuiObject, box: Box, scale: number): Box
	if not object:IsA("TextLabel") or object.BackgroundTransparency < 1 or object.TextScaled then
		return box
	end
	local size = object.TextBounds * scale
	local left = if object.TextXAlignment == Enum.TextXAlignment.Left
		then box.left
		elseif object.TextXAlignment == Enum.TextXAlignment.Right then box.right - size.X
		else (box.left + box.right - size.X) / 2
	local top = if object.TextYAlignment == Enum.TextYAlignment.Top
		then box.top
		elseif object.TextYAlignment == Enum.TextYAlignment.Bottom then box.bottom - size.Y
		else (box.top + box.bottom - size.Y) / 2
	return { left = left, top = top, right = left + size.X, bottom = top + size.Y }
end

local function empty(box: Box): boolean
	return box.right - box.left <= 1 or box.bottom - box.top <= 1
end

local function path(object: Instance): string
	local names = {}
	local at: Instance? = object
	while at and at ~= root do
		table.insert(names, 1, at.Name)
		at = at.Parent
	end
	return table.concat(names, ".")
end

-- `backs` is what covers the screen behind a panel and takes the touches there.
local texts, buttons, objects, backs = {}, {}, {}, {}

-- `scale` is what every UIScale above multiplies sizes by, and `clip` what a list above cuts off.
local function visit(object: Instance, scale: number, clip: Box?, gui: string, order: number, world: boolean)
	if object:IsA("LayerCollector") then
		if not object.Enabled then
			return
		end
		gui = object.Name
		-- A sign standing in the world is on no edge of the screen.
		world = not object:IsA("ScreenGui")
		order = if object:IsA("ScreenGui") then object.DisplayOrder else -1
	elseif object:IsA("GuiObject") then
		if not object.Visible or (object:IsA("CanvasGroup") and object.GroupTransparency > 0.95) then
			return
		end
	end
	local uiScale = object:FindFirstChildOfClass("UIScale")
	if uiScale then
		scale *= uiScale.Scale
	end
	if object:IsA("GuiObject") and object.Name ~= TOUCH_AREA then
		local box = boxOf(object)
		local seen = if clip then cut(box, clip) else box
		local onScreen = world
			or (box.left < WIDTH and box.top < HEIGHT and box.right > 0 and box.bottom > 0 and not empty(seen))
		local isButton = object:IsA("GuiButton") and object.Active and object.Interactable
		local area = if isButton then object:FindFirstChild(TOUCH_AREA) else nil
		local touch = if area and area:IsA("GuiObject") and area.Visible then boxOf(area) else nil
		-- One scrolled out of sight counts too while it has an area, which it shouldn't have.
		if isButton and not empty(box) and (onScreen or touch) then
			table.insert(buttons, {
				path = path(object),
				gui = gui,
				order = order,
				world = if world then true else nil,
				box = sent(box),
				seen = sent(seen),
				touch = if touch then sent(touch) else nil,
				-- What its list shows.
				clip = if clip then sent(clip) else nil,
			})
		end
		if object.Active and box.right - box.left >= WIDTH * 0.9 and box.bottom - box.top >= HEIGHT * 0.9 then
			table.insert(backs, { gui = gui, order = order })
		end
		if onScreen and not empty(box) then
			local name = path(object)
			if (object:IsA("TextLabel") or object:IsA("TextButton")) and object.ContentText ~= "" then
				if object.TextTransparency < 0.9 and object.Name ~= "Shadow" then
					local size = object.TextSize * scale
					if object.TextScaled then
						size = math.min(object.TextBounds.Y * scale, box.bottom - box.top)
					end
					-- Studio also says that words a fraction of a point over don't fit, which nobody sees.
					local over = object.TextBounds * scale - object.AbsoluteSize
					local fits = object.TextFits
						or object.TextTruncate ~= Enum.TextTruncate.None
						or (not object.TextScaled and over.X <= 1.5 and over.Y <= 1.5)
					table.insert(texts, {
						path = name,
						text = string.sub(object.ContentText, 1, 40),
						size = math.round(size * 100) / 100,
						fits = fits,
					})
				end
			end
			local drawn = drawnBox(object, box, scale)
			if clip then
				drawn = cut(drawn, clip)
			end
			if not world and overEdge(drawn) then
				table.insert(objects, { path = name, seen = sent(drawn) })
			end
		end
		if object.ClipsDescendants or object:IsA("CanvasGroup") then
			clip = seen
		end
	end
	for _, child in object:GetChildren() do
		visit(child, scale, clip, gui, order, world)
	end
end

visit(root, 1, nil, "", 0, false)

return HttpService:JSONEncode({
	width = WIDTH,
	height = HEIGHT,
	texts = texts,
	buttons = buttons,
	objects = objects,
	backs = backs,
})
