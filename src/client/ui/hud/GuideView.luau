--!strict
--# selene: allow(mixed_table)
-- What the guide says, and what it points at: a button, or whatever is in the world but out of view. What it says is
-- one slim line hanging under the Core Quest card, on the right edge: the quest says what to get done and the line says
-- the next step towards it, so they read as one thing, and the middle of the screen stays clear. HudLayout says where
-- it goes. A line too long for its place is drawn smaller.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Comfort = require("../../state/Comfort")
local Actions = require("../../input/Actions")
local Anchors = require("../Anchors")
local EdgeAim = require("../EdgeAim")
local HudLayout = require("../HudLayout")
local Icon = require("../components/Icon")
local KeyHint = require("../components/KeyHint")
local Label = require("../components/Label")
local Measure = require("../Measure")
local Motion = require("../Motion")
local New = require("../New")
local NoticeLane = require("../NoticeLane")
local Placed = require("./Placed")
local Pointer = require(script.Parent.Parent.Parent.guide.Pointer)
local Reachable = require("../Reachable")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

-- The size of the line's words, and the smallest they are drawn to fit.
local TEXT = { regular = 19, compact = 14 }
local SMALLEST = 0.7

local ARROW = 64
local BOB = 12
local BOB_SECONDS = 0.45
-- For something out of view, where the arrow's point keeps to, in design pixels from the edges: clear of the depth
-- gauge on the right, the menu on the left while it shows, the cash and quest card at the top, and the buttons and
-- hotbar at the bottom. See EdgeAim.
local EDGES = {
	regular = { side = 120, rail = 130, top = 150, bottom = 120, buildBottom = 150 },
	compact = { side = 80, rail = 80, top = 130, bottom = 90, buildBottom = 100 },
}
-- From the sides while building by touch, which has buttons there.
local BUTTONS_EDGE = 250
-- Between the arrow's point and what it says.
local LABEL_GAP = 12

local KEY = "{key}"

local RING_ROUND = Placed.RING_ROUND

-- The soft glow round what the guide points at, from the inside out: each band wider and fainter. See makeGlow.
local GLOW_BANDS = {
	{ thickness = 5, transparency = 0.5 },
	{ thickness = 11, transparency = 0.72 },
	{ thickness = 19, transparency = 0.86 },
}
local GLOW_CORNER = 16
local GLOW_OUTSIDE = 3

local function Line(compact: boolean): any
	local look = HudLayout.of(compact).guide
	local fullText = if compact then TEXT.compact else TEXT.regular
	local shown = Vide.source(nil :: Store.Guide?)
	Vide.effect(function()
		local guide = Store.guide()
		if guide then
			shown(guide)
		end
	end)
	-- With the Shop open, the line names the row the guide's hand is on. It goes along the top, over the dimmed HUD
	-- and clear of the Shop's window, where a toast goes: one of them at a time, and the toast first.
	local function over(): NoticeLane.Lane?
		if
			Store.guide() == nil
			or Store.screen() ~= "shop"
			or Store.cinematic() ~= nil
			or Store.banner() ~= nil
			or #Store.toasts() > 0
		then
			return nil
		end
		local panel = Viewport.panel()
		local lane = NoticeLane.overScreen(HudLayout.of(compact).top, look.height, if panel then panel.top - 2 else 0)
		return if lane.hidden then nil else lane
	end
	local function present(): boolean
		return Placed.guideShown() or over() ~= nil
	end
	-- How big it is drawn where it is: smaller where there is little room over the Shop's window.
	local fit = Vide.source(1)
	local scale: UIScale = New("UIScale")({
		Motion.animate({
			Scale = function()
				return if present() then fit() else 0
			end,
		}, function()
			return if present() then Theme.motion.panelIn else Theme.motion.panelOut
		end),
	})
	Vide.effect(function()
		Store.guide()
		if Vide.untrack(present) then
			Motion.pop(scale, 1.12)
		end
	end)

	-- The words before the button, and after it.
	local function words(): (string, string)
		local guide = shown()
		if guide == nil then
			return "", ""
		end
		local from, to = string.find(guide.text, KEY, 1, true)
		if from == nil or to == nil then
			return guide.text, ""
		end
		return (string.gsub(string.sub(guide.text, 1, from - 1), "%s+$", "")),
			(string.gsub(string.sub(guide.text, to + 1), "^%s+", ""))
	end
	local function action(): string?
		local guide = shown()
		return if guide and string.find(guide.text, KEY, 1, true) then guide.action else nil
	end
	local pad = look.height * 0.45
	-- How big the words are drawn, so that the line is no wider than its place.
	local function textSize(): number
		local before, after = words()
		local wide = Measure.text(before, fullText) + Measure.text(after, fullText)
		if action() then
			wide += fullText * 2.4
		end
		local room = look.widest - 2 * pad
		return math.floor(fullText * math.clamp(room / math.max(wide, 1), SMALLEST, 1))
	end
	local function part(index: number): any
		local function text(): string
			return (select(index, words()))
		end
		return Label({
			Text = text,
			size = fullText,
			TextSize = textSize,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = index * 2,
			Visible = function()
				return text() ~= ""
			end,
		})
	end
	local hints: { [string]: () -> any } = {}
	for _, context in Actions.contexts do
		for _, one in context.actions do
			hints[one.name] = function()
				return KeyHint({ action = one.name, size = fullText * 1.1, LayoutOrder = 3 })
			end
		end
	end

	-- Where it hangs from: the last place the layout gave it, which it keeps while it leaves. Under the card by its
	-- right corner, or along the top by its middle.
	local corner = Vide.source(Vector2.zero)
	local anchor = Vide.source(Vector2.new(1, 0))
	Vide.effect(function()
		local lane = over()
		local guide = Placed.now().guide
		if lane then
			anchor(Vector2.new(0.5, 0))
			corner(Vector2.new(Viewport.size().X / 2, lane.tops[1]))
			fit(lane.scale)
		elseif guide then
			anchor(Vector2.new(1, 0))
			corner(Vector2.new(guide.right, guide.top))
			fit(1)
		end
	end)

	return New("Frame")({
		Name = "GuideLine",
		AnchorPoint = anchor,
		Position = function()
			local at = corner()
			return UDim2.fromOffset(at.X, at.Y)
		end,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, look.height),
		BackgroundColor3 = Theme.colors.white,
		Visible = Motion.linger(present, Theme.motion.panelOut.Time),
		scale,
		Shape.corner(look.height * 0.42),
		Shape.fill(Theme.fills.purple),
		Shape.outline(Theme.stroke.medium),
		New("UIPadding")({
			PaddingLeft = UDim.new(0, pad),
			PaddingRight = UDim.new(0, pad),
		}),
		New("UIListLayout")({
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, fullText * 0.35),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		part(1),
		Vide.switch(action :: any)(hints :: any),
		part(2),
	})
end

-- Whether something can be seen and pressed: on the screen, not scrolled out of sight or behind an open screen.
local function isSeen(object: GuiObject, screen: Vector2): boolean
	local at: Instance? = object
	local clips: { Reachable.Box } = {}
	while at and at:IsA("GuiObject") do
		if not at.Visible then
			return false
		end
		if at ~= object and at.ClipsDescendants then
			local corner, size = at.AbsolutePosition, at.AbsoluteSize
			table.insert(clips, { x0 = corner.X, y0 = corner.Y, x1 = corner.X + size.X, y1 = corner.Y + size.Y })
		end
		at = at.Parent
	end
	if at == nil then
		return false
	end
	local root = object:FindFirstAncestorWhichIsA("ScreenGui")
	local middle = object.AbsolutePosition + object.AbsoluteSize / 2
	return Reachable.check({
		x = middle.X,
		y = middle.Y,
		screen = { x0 = 0, y0 = 0, x1 = screen.X, y1 = screen.Y },
		clips = clips,
		inScreen = root ~= nil and root.Name == "Screens",
		screenOpen = Vide.untrack(Store.screen) ~= nil,
		answering = Vide.untrack(Store.vault) ~= nil,
	})
end

-- What the guide points at glows softly in gold round its edge, as a find's card does: bands that fade outwards, just
-- outside its dark outline, which breathe in strength but never in size, so the button never seems to move. Never a
-- hard ring. The glow goes inside the button itself, under its own keycap and words, so it never covers them.
local function makeGlow(): Frame
	local bands = {}
	for index, band in GLOW_BANDS do
		table.insert(
			bands,
			New("Frame")({
				Name = `Band{index}`,
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				Shape.corner(GLOW_CORNER),
				New("UIStroke")({
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					Color = Theme.colors.gold,
					Thickness = band.thickness,
					Transparency = band.transparency,
				}),
			})
		)
	end
	return New("Frame")({
		Name = "GuideGlow",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		-- Just outside the button's own outline.
		Size = UDim2.new(1, GLOW_OUTSIDE * 2, 1, GLOW_OUTSIDE * 2),
		-- Under everything else in the button, keycap included.
		ZIndex = 0,
		bands,
	})
end

local glow: Frame? = nil

-- Puts the glow on `target`, or takes it away with nil. `beat` is how far through its breath it is, 0 to 1.
local function glowOn(target: GuiObject?, beat: number, compact: boolean)
	local current = glow
	if target == nil then
		if current then
			-- A glow inside a button that has gone has gone with it, and can't be moved.
			pcall(function()
				current.Parent = nil
			end)
		end
		return
	end
	local shown: Frame
	if current and pcall(function()
		current.Parent = target
	end) then
		shown = current
	else
		shown = makeGlow()
		shown.Parent = target
		glow = shown
	end
	for index, band in GLOW_BANDS do
		local holder = shown:FindFirstChild(`Band{index}`)
		local stroke = if holder then holder:FindFirstChildOfClass("UIStroke") else nil
		if stroke then
			stroke.Thickness = if compact then band.thickness * 0.6 else band.thickness
			stroke.Transparency = band.transparency + (1 - band.transparency) * 0.35 * (1 - beat)
		end
	end
end

local function Finger(): any
	local arrow: Frame = Icon({
		name = "pointer",
		size = ARROW,
		AnchorPoint = Vector2.new(0.5, 1),
		Visible = false,
		ZIndex = 8,
	})
	-- Only where the arrow goes: what it points at glows instead, see `glowOn`.
	local ring: Frame = New("Frame")({
		Name = "Ring",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Visible = false,
		ZIndex = 7,
	})
	local note: TextLabel = Label({
		Name = "Note",
		Text = "",
		size = 24,
		AutomaticSize = Enum.AutomaticSize.XY,
		Visible = false,
		ZIndex = 8,
	})
	local root: Frame = New("Frame")({
		Name = "Finger",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		arrow,
		ring,
		note,
	})

	-- Puts the arrow's point somewhere, in pixels from the root's corner. `turn` is which way it points: 0 is down.
	local function aim(x: number, y: number, turn: number, beat: number)
		local scale = Viewport.scale()
		local back = math.rad(turn)
		-- Away from what it points at.
		local out = Vector2.new(math.sin(back), -math.cos(back)) * (ARROW / 2 + 4 + BOB * beat)
		arrow.AnchorPoint = Vector2.new(0.5, 0.5)
		arrow.Position = UDim2.fromOffset(x / scale + out.X, y / scale + out.Y)
		arrow.Rotation = turn
		arrow.Visible = true
	end

	local function frame()
		local beat = if Comfort.still() then 0 else 0.5 + 0.5 * math.sin(os.clock() / BOB_SECONDS * math.pi)
		local size, corner = root.AbsoluteSize, root.AbsolutePosition
		local name = Vide.untrack(Store.guideAnchor)
		local anchor = if name then Anchors.get(name) else nil
		local isBusy = Vide.untrack(Store.cinematic) ~= nil or Vide.untrack(Store.reveal) ~= nil
		if anchor and not isBusy and isSeen(anchor, size + corner) then
			local scale = Viewport.scale()
			local around = if name and RING_ROUND[name] then Anchors.get(RING_ROUND[name]) else nil
			local whole = around ~= nil and isSeen(around, size + corner)
			if around and whole then
				anchor = around
			end
			local at, span = anchor.AbsolutePosition - corner, anchor.AbsoluteSize
			local middle = at + span / 2
			ring.Position = UDim2.fromOffset(middle.X / scale, middle.Y / scale)
			-- Closer and thinner on a phone, where what is beside the target is close to it.
			local compact = Vide.untrack(Viewport.compact)
			glowOn(anchor, beat, compact)
			ring.Visible = true
			if name and string.match(name, "^floor%d+$") then
				-- A layer button on the right edge: an arrow from the left would sit on the guide's line, which says
				-- which layer already. The glow is enough.
				arrow.Visible = false
			elseif middle.X < size.X * 0.2 then
				aim(at.X + span.X, middle.Y, 90, beat)
			elseif middle.X > size.X * 0.6 and middle.Y < size.Y * 0.4 then
				-- The cards in the top right corner have the guide's line and the notices under them: from the left.
				aim(at.X, middle.Y, -90, beat)
			elseif middle.Y > size.Y * 0.4 then
				aim(middle.X, at.Y, 0, beat)
			else
				aim(middle.X, at.Y + span.Y, 180, beat)
			end
			return
		end
		ring.Visible = false
		glowOn(nil, 0, false)
		arrow.Visible = false
		note.Visible = false

		-- Towards whatever is out of view in the world.
		local target, camera = Pointer.at(), workspace.CurrentCamera
		if target == nil or camera == nil or isBusy then
			return
		end
		local point, visible = camera:WorldToViewportPoint(target)
		if visible then
			return
		end
		local relative = camera.CFrame:PointToObjectSpace(target)
		local way = Vector2.new(relative.X, -relative.Y)
		if relative.Z > 0 and math.abs(way.X) < 1 then
			-- Straight behind.
			way = Vector2.new(1, 0)
		elseif relative.Z > 0 then
			way = Vector2.new(way.X, 0)
		elseif point.Z > 0 then
			way = Vector2.new(point.X, point.Y) - camera.ViewportSize / 2
		end
		way = if way.Magnitude > 0.001 then way.Unit else Vector2.new(0, 1)
		local scale = Viewport.scale()
		local edges = if Vide.untrack(Viewport.compact) then EDGES.compact else EDGES.regular
		local isBuilding = Vide.untrack(Store.buildActive)
		local side = if isBuilding and Vide.untrack(Store.inputMode) == "touch"
			then math.max(edges.side, BUTTONS_EDGE)
			else edges.side
		local top = edges.top
		local placed = EdgeAim.place({
			width = size.X,
			height = size.Y,
			way = { x = way.X, y = way.Y },
			box = {
				left = (if isBuilding then side else math.max(side, edges.rail)) * scale,
				top = (top + LABEL_GAP) * scale,
				right = size.X - side * scale,
				bottom = size.Y - (if isBuilding then edges.buildBottom else edges.bottom) * scale,
			},
		})
		aim(placed.x, placed.y, placed.turn, beat)
		EdgeAim.guide = { x = placed.x, y = placed.y, at = os.clock() }
		local label = Pointer.label()
		if label then
			-- On the inside of the arrow, away from the edge.
			local x, y = placed.x / scale, placed.y / scale
			local out = ARROW + LABEL_GAP
			if placed.side == "left" then
				note.AnchorPoint = Vector2.new(0, 0.5)
				note.Position = UDim2.fromOffset(x + out, y)
			elseif placed.side == "right" then
				note.AnchorPoint = Vector2.new(1, 0.5)
				note.Position = UDim2.fromOffset(x - out, y)
			else
				note.AnchorPoint = Vector2.new(0.5, 0)
				note.Position = UDim2.fromOffset(x, y + out)
			end
			note.Text = label
			note.Visible = true
		end
	end
	Vide.cleanup(RunService.PreRender:Connect(frame))
	return root
end

return function(): any
	return {
		Vide.switch(Viewport.compact)({
			[true] = function()
				return Line(true)
			end,
			[false] = function()
				return Line(false)
			end,
		}),
		Finger(),
	}
end
