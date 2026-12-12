--!strict
-- Keeps the words that float in the world readable: each label registered here is drawn at least LabelLayout's least
-- height on the screen, however far away, and moved up when it would overlap a more important one. Status badges,
-- break markers, fuel icons and the lift and pad signs all use it.

local RunService = game:GetService("RunService")

local LabelLayout = require("./LabelLayout")

local WorldLabels = {}

-- How much each kind of label matters, when two would overlap: the higher keeps its place.
WorldLabels.BREAK = 4
WorldLabels.SIGN = 3
WorldLabels.BADGE = 2
WorldLabels.ICON = 1

type Entry = {
	-- Its size in studs, as if it were sized by Scale.
	wide: number,
	high: number,
	priority: number,
	minHeight: number?,
	-- Its own SizeOffset, before any lift.
	base: Vector2,
}

local entries: { [BillboardGui]: Entry } = {}
local started = false

-- Where a label is drawn from.
local function anchorOf(gui: BillboardGui): Vector3?
	local adornee = gui.Adornee
	local at: Vector3? = nil
	if adornee and adornee:IsA("Attachment") then
		at = adornee.WorldPosition
	elseif adornee and adornee:IsA("BasePart") then
		at = adornee.Position
	end
	return if at then at + gui.StudsOffsetWorldSpace else nil
end

local function frame()
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local screenHeight = camera.ViewportSize.Y
	local from = camera.CFrame.Position
	local shown: { BillboardGui } = {}
	local rects: { LabelLayout.Rect } = {}
	for gui, entry in entries do
		if gui.Parent == nil then
			entries[gui] = nil
			continue
		end
		local at = if gui.Enabled then anchorOf(gui) else nil
		if at == nil or (at - from).Magnitude > gui.MaxDistance then
			continue
		end
		local point = camera:WorldToViewportPoint(at)
		if point.Z <= 0 then
			continue
		end
		local width, height =
			LabelLayout.pixels(entry.wide, entry.high, point.Z, camera.FieldOfView, screenHeight, entry.minHeight)
		gui.Size = UDim2.fromOffset(width, height)
		table.insert(shown, gui)
		table.insert(rects, {
			x = point.X + entry.base.X * width,
			y = point.Y - entry.base.Y * height,
			width = width,
			height = height,
			priority = entry.priority,
		})
	end
	local lifts = LabelLayout.stack(rects)
	for index, gui in shown do
		local entry = entries[gui]
		local offset = entry.base + Vector2.new(0, lifts[index])
		if gui.SizeOffset ~= offset then
			gui.SizeOffset = offset
		end
	end
end

local function start()
	if not started then
		started = true
		RunService.PreRender:Connect(frame)
	end
end

-- Keeps a label readable. `wide` and `high` are its size in studs; `minHeight` its least height in pixels, if not
-- LabelLayout's.
function WorldLabels.add(gui: BillboardGui, wide: number, high: number, priority: number, minHeight: number?)
	start()
	entries[gui] = { wide = wide, high = high, priority = priority, minHeight = minHeight, base = gui.SizeOffset }
	gui.Size = UDim2.fromOffset(0, 0)
end

-- A label's new size in studs, or how much it matters.
function WorldLabels.resize(gui: BillboardGui, wide: number, high: number, priority: number?)
	local entry = entries[gui]
	if entry then
		entry.wide, entry.high = wide, high
		if priority then
			entry.priority = priority
		end
	end
end

-- Where a label sits beside its anchor, as shares of its own size: SizeOffset before it's moved out of the way.
function WorldLabels.setBase(gui: BillboardGui, base: Vector2)
	local entry = entries[gui]
	if entry then
		entry.base = base
	end
end

return WorldLabels
