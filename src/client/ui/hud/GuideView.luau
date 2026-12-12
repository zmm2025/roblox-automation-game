--!strict
--# selene: allow(mixed_table)
-- What the guide says, on a banner at the top of the screen, and what it points at: a button, or whatever is in the
-- world but out of view.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Comfort = require("../../state/Comfort")
local Actions = require("../../input/Actions")
local Anchors = require("../Anchors")
local EdgeAim = require("../EdgeAim")
local Icon = require("../components/Icon")
local KeyHint = require("../components/KeyHint")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Pointer = require(script.Parent.Parent.Parent.guide.Pointer)
local Reachable = require("../Reachable")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

local REGULAR = { height = 58, text = 30, top = 76, shift = 0, buildTop = 22, buildShift = 0, gap = 8 }
-- Below what is in the corners, which nearly meet.
local COMPACT = { height = 34, text = 18, top = 80, shift = -34, buildTop = 34, buildShift = 40, gap = 6 }

local ARROW = 64
local BOB = 12
local BOB_SECONDS = 0.45
-- For something out of view, where the arrow's point keeps to, in design pixels from the edges: clear of the depth
-- gauge on the right, the menu on the left while it shows, the cash and quest card at the top, and the buttons and
-- hotbar at the bottom. See EdgeAim.
local EDGES = {
	regular = { side = 170, rail = 230, top = 190, bottom = 160, buildBottom = 262 },
	compact = { side = 110, rail = 140, top = 100, bottom = 100, buildBottom = 165 },
}
-- From the sides while building by touch, which has buttons there.
local BUTTONS_EDGE = 250
-- Between the arrow's point and what it says.
local LABEL_GAP = 12

local KEY = "{key}"

local function Banner(layout: typeof(REGULAR)): any
	local shown = Vide.source(nil :: Store.Guide?)
	Vide.effect(function()
		local guide = Store.guide()
		if guide then
			shown(guide)
		end
	end)
	local function present(): boolean
		-- One thing at a time.
		return Store.guide() ~= nil
			and Store.screen() == nil
			and Store.moment() == nil
			and Store.banner() == nil
			and Store.cinematic() == nil
			and Store.reveal() == nil
	end
	local scale: UIScale = New("UIScale")({
		Motion.animate({
			Scale = function()
				return if present() then 1 else 0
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
	local function part(index: number): any
		local function text(): string
			return (select(index, words()))
		end
		return Label({
			Text = text,
			size = layout.text,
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
		for _, action in context.actions do
			hints[action.name] = function()
				return KeyHint({ action = action.name, size = layout.text * 1.15, LayoutOrder = 3 })
			end
		end
	end
	local function action(): string?
		local guide = shown()
		return if guide and string.find(guide.text, KEY, 1, true) then guide.action else nil
	end

	local function topOf(): number
		local isBuilding = Store.buildActive()
		-- And below the event chip, the power meter and the chips under it, however many there are.
		return math.max(if isBuilding then layout.buildTop else layout.top, Viewport.topRowBottom() + layout.gap)
	end
	-- For the notices, which go below it.
	Vide.effect(function()
		Viewport.guideBottom(if present() then topOf() + layout.height else 0)
	end)
	Vide.cleanup(function()
		Viewport.guideBottom(0)
	end)

	return New("Frame")({
		Name = "Banner",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = function()
			local shift = if Store.buildActive() then layout.buildShift else layout.shift
			return UDim2.new(0.5, shift, 0, topOf())
		end,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, layout.height),
		BackgroundColor3 = Theme.colors.white,
		Visible = Motion.linger(present, Theme.motion.panelOut.Time),
		scale,
		Shape.corner(Theme.radius.round),
		Shape.fill(Theme.fills.purple),
		Shape.outline(Theme.stroke.thick),
		New("UIPadding")({
			PaddingLeft = UDim.new(0, layout.height * 0.5),
			PaddingRight = UDim.new(0, layout.height * 0.5),
		}),
		New("UIListLayout")({
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, layout.text * 0.4),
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

local function Finger(): any
	local arrow: Frame = Icon({
		name = "pointer",
		size = ARROW,
		AnchorPoint = Vector2.new(0.5, 1),
		Visible = false,
		ZIndex = 8,
	})
	local ring: Frame = New("Frame")({
		Name = "Ring",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Visible = false,
		ZIndex = 7,
		Shape.corner(18),
		Shape.outline(5, Theme.colors.gold),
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
			local at, span = anchor.AbsolutePosition - corner, anchor.AbsoluteSize
			local middle = at + span / 2
			ring.Position = UDim2.fromOffset(middle.X / scale, middle.Y / scale)
			local grow = 10 + 8 * beat
			ring.Size = UDim2.fromOffset(span.X / scale + grow, span.Y / scale + grow)
			ring.Visible = true
			if middle.X < size.X * 0.2 then
				aim(at.X + span.X, middle.Y, 90, beat)
			elseif middle.Y > size.Y * 0.4 then
				aim(middle.X, at.Y, 0, beat)
			else
				aim(middle.X, at.Y + span.Y, 180, beat)
			end
			return
		end
		ring.Visible = false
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
		local top = math.max(edges.top, Vide.untrack(Viewport.topRowBottom), Vide.untrack(Viewport.guideBottom))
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
				return Banner(COMPACT)
			end,
			[false] = function()
				return Banner(REGULAR)
			end,
		}),
		Finger(),
	}
end
