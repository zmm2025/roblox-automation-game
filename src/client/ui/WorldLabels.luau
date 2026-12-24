--!strict
-- Keeps the words that float in the world readable and out of the way: each label registered here is drawn at least
-- LabelLayout's least height on the screen, however far away, and no bigger than its most close up; it is moved up when
-- it would overlap a more important one; and it isn't drawn where it would sit under the HUD. A button that the player
-- needs slides clear of the HUD instead, and is big enough for a thumb while they are near it: see WorldLabels.button.
-- Status badges, break markers, fuel icons and the lift and pad signs all use it. Of the status badges and the break
-- markers' labels, only the few nearest the camera and the one under the pointer have their words: see
-- WorldLabels.wordy.

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local LabelLayout = require("./LabelLayout")
local Viewport = require("./Viewport")
local FrameProbe = require("../FrameProbe")

local WorldLabels = {}

-- How much each kind of label matters, when two would overlap: see LabelLayout.
WorldLabels.BREAK = LabelLayout.BREAK
WorldLabels.BADGE = LabelLayout.BADGE
WorldLabels.ICON = LabelLayout.ICON
WorldLabels.SIGN = LabelLayout.SIGN

-- The most each kind is drawn, in design pixels high.
local MOST_HEIGHT: { [number]: number } = {
	[WorldLabels.BREAK] = 36,
	[WorldLabels.SIGN] = 28,
	[WorldLabels.BADGE] = 36,
	[WorldLabels.ICON] = 30,
}

type Entry = {
	-- Its size in studs, as if it were sized by Scale.
	wide: number,
	high: number,
	priority: number,
	minHeight: number?,
	-- Its own SizeOffset, before any lift.
	base: Vector2,
	-- How many rows it has, such as buttons one over the other: its least and most heights are for each.
	rows: number,
	-- The most each row is drawn, in design pixels high, if not its kind's.
	most: number?,
	-- Whether it asks WorldLabels.wordy: it has its words only when it's one of the nearest that do.
	asks: boolean,
	-- For a label that keeps its own size in pixels, and is only kept off the HUD: that size.
	fixed: UDim2?,
	-- Its own MaxDistance: how many studs away it is still drawn.
	reach: number,
	-- Whether it slides clear of the HUD rather than hiding, and how far it has slid: before it moves out of another
	-- label's way, and again after.
	slides: boolean?,
	slid: LabelLayout.Slide?,
	slidAgain: LabelLayout.Slide?,
	-- Its own StudsOffset, before it's brought nearer.
	own: Vector3?,
	-- The least height of each of its rows, in pixels, while the player is near it, by touch.
	thumb: number?,
}

-- How near the player has to be to a button in the world for it to be big enough for a thumb, and from where on it is no
-- bigger than any other label, in studs.
local NEAR_STUDS, FAR_STUDS = 24, 60
-- How far in front of the camera such a button is, in studs, so that nothing in the world is in front of it.
local FRONT_STUDS = 3

-- A badge drawn shorter than this, in design pixels, as one far off is, shows its icon alone: its words would be too
-- small to read.
local WORDY_HEIGHT = 34

local entries: { [BillboardGui]: Entry } = {}
local started = false
-- The badges that have their words this frame.
local wordy: { [BillboardGui]: boolean } = {}
-- Where the HUD is, in pixels.
local keepOut: { LabelLayout.Area } = {}
-- The same for buttons, with what comes and goes that they move aside for, and the screen they stay on.
local clearOf: { LabelLayout.Area } = {}
local screen: LabelLayout.Area? = nil
local HIDDEN = UDim2.fromOffset(0, 0)
-- The reach, in studs, of a label that isn't drawn.
local NO_REACH = 0.01

-- Takes a label off the screen. No size alone is not enough: Roblox goes on drawing scaled words at the size they last
-- had, without the plate behind them. Its Enabled is left alone, as that belongs to whoever made the label.
local function hide(gui: BillboardGui)
	gui.Size = HIDDEN
	gui.MaxDistance = NO_REACH
end

local function show(gui: BillboardGui, size: UDim2, reach: number)
	gui.Size = size
	gui.MaxDistance = reach
end

-- Where a label is drawn from: its anchor, moved by its offsets in the world and, as Roblox does, along the camera's
-- own axes. A lift's sign sits to one side of its tube this way, and is kept off the HUD where it is really drawn.
local function anchorOf(gui: BillboardGui, own: Vector3?, camera: CFrame): Vector3?
	local adornee = gui.Adornee
	local at: Vector3? = nil
	if adornee and adornee:IsA("Attachment") then
		at = adornee.WorldPosition
	elseif adornee and adornee:IsA("BasePart") then
		at = adornee.Position
	end
	if at == nil then
		return nil
	end
	local offset = own or gui.StudsOffset
	return at
		+ gui.StudsOffsetWorldSpace
		+ camera.RightVector * offset.X
		+ camera.UpVector * offset.Y
		- camera.LookVector * offset.Z
end

local function frame()
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local screenHeight = camera.ViewportSize.Y
	local from = camera.CFrame.Position
	local scale = Viewport.scale()
	local whole: LabelLayout.Area = screen
		or { left = 0, top = 0, right = camera.ViewportSize.X, bottom = screenHeight }
	local shown: { BillboardGui } = {}
	local rects: { LabelLayout.Rect } = {}
	local badgeGuis: { BillboardGui } = {}
	local badges: { LabelLayout.Badge } = {}
	for gui, entry in entries do
		if gui.Parent == nil then
			entries[gui] = nil
			wordy[gui] = nil
			continue
		end
		local at = if gui.Enabled then anchorOf(gui, entry.own, camera.CFrame) else nil
		if at == nil or (at - from).Magnitude > entry.reach then
			entry.slid, entry.slidAgain = nil, nil
			continue
		end
		local point = camera:WorldToViewportPoint(at)
		if point.Z <= 0 then
			entry.slid, entry.slidAgain = nil, nil
			continue
		end
		local fixed = entry.fixed
		local width, height
		local isNear = false
		if fixed then
			width, height = fixed.X.Offset, fixed.Y.Offset
		else
			local most = (entry.most or MOST_HEIGHT[entry.priority] or LabelLayout.MAX_HEIGHT) * scale * entry.rows
			local least = entry.minHeight or LabelLayout.MIN_HEIGHT
			if entry.thumb then
				-- The camera's focus is the player's head, however far out it is zoomed.
				local away = (at - camera.Focus.Position).Magnitude
				least = LabelLayout.leastFor(away, entry.thumb, least, NEAR_STUDS, FAR_STUDS)
				isNear = away <= NEAR_STUDS
			end
			width, height = LabelLayout.pixels(
				entry.wide,
				entry.high,
				point.Z,
				camera.FieldOfView,
				screenHeight,
				least * entry.rows,
				most
			)
		end
		local rect = {
			x = point.X + entry.base.X * width,
			y = point.Y - entry.base.Y * height,
			width = width,
			height = height,
			priority = entry.priority,
		}
		if entry.slides then
			local slide = LabelLayout.slide(rect, clearOf, whole, entry.slid)
			entry.slid = slide
			if slide == nil then
				hide(gui)
				continue
			end
			rect.x += slide.x
			rect.y += slide.y
			-- Bigger than its place in the world, or off it, it would be cut by the rock and the machines beside it. So
			-- it comes nearer, straight towards the camera, where it looks the same and nothing is in front of it.
			local offset = entry.own or Vector3.zero
			if (isNear or slide.x ~= 0 or slide.y ~= 0) and point.Z > FRONT_STUDS then
				offset += camera.CFrame:PointToObjectSpace(at) * (FRONT_STUDS / point.Z - 1)
			end
			if gui.StudsOffset ~= offset then
				gui.StudsOffset = offset
			end
		elseif LabelLayout.covered(rect, keepOut) or LabelLayout.cutAtBottom(rect, screenHeight) then
			-- Under the HUD, or half off the bottom: not drawn until it's clear.
			hide(gui)
			continue
		end
		if fixed then
			show(gui, fixed, entry.reach)
			continue
		end
		show(gui, UDim2.fromOffset(width, height), entry.reach)
		table.insert(shown, gui)
		table.insert(rects, rect)
		if entry.asks then
			table.insert(badgeGuis, gui)
			table.insert(badges, { x = rect.x, y = rect.y, height = height, depth = point.Z })
		end
	end
	local lifts = LabelLayout.stack(rects)
	for index, gui in shown do
		local entry = entries[gui]
		local rect = rects[index]
		local slid = entry.slid
		if slid then
			local lifted = table.clone(rect)
			lifted.y -= lifts[index] * rect.height
			local again = LabelLayout.slide(lifted, clearOf, whole, entry.slidAgain)
			entry.slidAgain = again
			if again == nil then
				hide(gui)
				continue
			end
			slid = { x = slid.x + again.x, y = slid.y + again.y }
		elseif LabelLayout.liftedCovered(rect, lifts[index], keepOut) then
			-- Moved up out of another's way: not drawn if that puts it under the HUD.
			hide(gui)
			continue
		end
		local offset = entry.base + Vector2.new(0, lifts[index])
		if slid then
			offset += Vector2.new(slid.x / rect.width, -slid.y / rect.height)
		end
		if gui.SizeOffset ~= offset then
			gui.SizeOffset = offset
		end
	end
	local pointer = nil
	if UserInputService.MouseEnabled then
		local mouse = UserInputService:GetMouseLocation()
		pointer = { x = mouse.X, y = mouse.Y }
	end
	table.clear(wordy)
	for index, has in LabelLayout.wordy(badges, pointer) do
		if has and badges[index].height >= WORDY_HEIGHT * scale then
			wordy[badgeGuis[index]] = true
		end
	end
end

local function start()
	if not started then
		started = true
		RunService.PreRender:Connect(FrameProbe.wrap("ui.WorldLabels", frame))
	end
end

-- Keeps a label readable. `wide` and `high` are its size in studs; `minHeight` its least height in pixels, if not
-- LabelLayout's. Its MaxDistance has to be set before this: from then on this module changes it.
function WorldLabels.add(gui: BillboardGui, wide: number, high: number, priority: number, minHeight: number?)
	start()
	entries[gui] = {
		wide = wide,
		high = high,
		priority = priority,
		minHeight = minHeight,
		base = gui.SizeOffset,
		rows = 1,
		asks = false,
		reach = gui.MaxDistance,
	}
	hide(gui)
end

-- For a label that keeps its own size in pixels: only keeps it out from under the HUD. Its MaxDistance has to be set
-- before this too.
function WorldLabels.keepClear(gui: BillboardGui)
	start()
	entries[gui] = {
		wide = 0,
		high = 0,
		priority = 0,
		base = gui.SizeOffset,
		rows = 1,
		asks = false,
		fixed = gui.Size,
		reach = gui.MaxDistance,
	}
end

-- A new size in pixels for a label that keeps its own size.
function WorldLabels.setFixed(gui: BillboardGui, size: UDim2)
	local entry = entries[gui]
	if entry then
		entry.fixed = size
	end
end

-- Whether a label is drawn with its words now: of the labels that ask this, it is one of the few nearest the camera, or
-- it is under the pointer. The rest are drawn without, so that a floor full of them doesn't fill the view with words.
function WorldLabels.wordy(gui: BillboardGui): boolean
	local entry = entries[gui]
	if entry then
		entry.asks = true
	end
	return wordy[gui] == true
end

-- Where the HUD is on the screen, in pixels: labels aren't drawn under these. Buttons in the world slide clear of them,
-- and of the ones in `also`, and stay on the `whole` screen.
function WorldLabels.setKeepOut(areas: { LabelLayout.Area }, also: { LabelLayout.Area }?, whole: LabelLayout.Area?)
	keepOut = areas
	clearOf = table.clone(areas)
	if also then
		table.move(also, 1, #also, #clearOf + 1, clearOf)
	end
	screen = whole
end

-- For a label that is a button the player needs: it slides clear of the HUD instead of hiding under it, and hides only
-- where it would have to go too far. While it is that big or has slid, it is drawn in front of everything in the world. `thumb` is the least height of each of its rows, in pixels, while the player is
-- near it: nil with a mouse, which needs no more than any other label's.
function WorldLabels.button(gui: BillboardGui, thumb: number?)
	local entry = entries[gui]
	if entry then
		entry.slides = true
		entry.own = entry.own or gui.StudsOffset
		entry.thumb = thumb
	end
end

-- Whether an area of the screen, in pixels, is under the HUD, for words in the world that place themselves.
function WorldLabels.underHud(area: LabelLayout.Area): boolean
	local rect = {
		x = (area.left + area.right) / 2,
		y = (area.top + area.bottom) / 2,
		width = area.right - area.left,
		height = area.bottom - area.top,
	}
	return LabelLayout.covered(rect :: any, keepOut)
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

-- How many rows tall a label is, such as buttons one over the other, and the most each is drawn, in design pixels high,
-- if not its kind's. Its least and most heights are for each row. The gaps between them can be counted in, as part of one.
function WorldLabels.setRows(gui: BillboardGui, rows: number, most: number?)
	local entry = entries[gui]
	if entry then
		entry.rows = math.max(rows, 1)
		entry.most = most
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
