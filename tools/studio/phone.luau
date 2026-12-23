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

local texts, buttons, objects = {}, {}, {}

-- `scale` is what every UIScale above multiplies sizes by, and `clip` what a list above cuts off.
local function visit(object: Instance, scale: number, clip: Box?, gui: string, world: boolean)
	if object:IsA("LayerCollector") then
		if not object.Enabled then
			return
		end
		gui = object.Name
		-- A sign standing in the world is on no edge of the screen.
		world = not object:IsA("ScreenGui")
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
			if object:IsA("GuiButton") and object.Active and object.Interactable then
				local area = object:FindFirstChild(TOUCH_AREA)
				local touch = if area and area:IsA("GuiObject") and area.Visible then sent(boxOf(area)) else nil
				table.insert(buttons, { path = name, gui = gui, box = sent(box), seen = sent(seen), touch = touch })
			end
			if not world and overEdge(seen) then
				table.insert(objects, { path = name, seen = sent(seen) })
			end
		end
		if object.ClipsDescendants or object:IsA("CanvasGroup") then
			clip = seen
		end
	end
	for _, child in object:GetChildren() do
		visit(child, scale, clip, gui, world)
	end
end

visit(root, 1, nil, "", false)

return HttpService:JSONEncode({ width = WIDTH, height = HEIGHT, texts = texts, buttons = buttons, objects = objects })
