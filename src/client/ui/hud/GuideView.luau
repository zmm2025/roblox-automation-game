--!strict
--# selene: allow(mixed_table)
-- What the guide says, and what it points at: a button, or whatever is in the world but out of view. What it says is
-- one slim line hanging under the Core Quest card, on the right edge: the quest says what to get done and the line says
-- the next step towards it, so they read as one thing, and the middle of the screen stays clear. HudLayout says where
-- it goes. A line too long for its place is drawn smaller.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Comfort = require("../../state/Comfort")
local Anchors = require("../Anchors")
local EdgeAim = require("../EdgeAim")
local GuidePoint = require("../GuidePoint")
local HudLayout = require("../HudLayout")
local Hints = require("../../input/Hints")
local Icon = require("../components/Icon")
local KeyHint = require("../components/KeyHint")
local Label = require("../components/Label")
local Measure = require("../Measure")
local Motion = require("../Motion")
local New = require("../New")
local Lane = require("./Lane")
local NoticeLane = require("../NoticeLane")
local Placed = require("./Placed")
local Pointer = require(script.Parent.Parent.Parent.guide.Pointer)
local Reachable = require("../Reachable")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Theme = require("../Theme")
local TouchArea = require("../components/TouchArea")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")
local FrameProbe = require("../../FrameProbe")

-- The size of the line's words, and the smallest they are drawn to fit.
local TEXT = { regular = 19, compact = 14 }
local SMALLEST = 0.7
-- The smallest its words are drawn over an open screen, in pixels, and how far it keeps from what is beside it there.
local LEAST_PIXELS = 12
local BESIDE = 8

local ARROW = HudLayout.ARROW.long
local BOB = HudLayout.ARROW.bob
local BOB_SECONDS = 0.45
-- How often to look again for anything that can be pressed where the arrow is.
local LOOK_SECONDS = 0.1
-- For something out of view: how far the arrow keeps from the HUD, and between the arrow and what it says.
local EDGE_GAP = 12
local LABEL_GAP = 12
local NOTE = 24

-- The glow round what the guide points at: how far past its edges each of its two layers reaches, in design pixels,
-- and how see-through each is at the faint and the bright end of a beat. It is a child of what it points at, so it
-- grows and shrinks with it as one piece, and it has no outline.
local GLOW = {
	regular = { outer = 36, inner = 18 },
	compact = { outer = 22, inner = 12 },
	outerFaint = 0.8,
	outerBright = 0.5,
	innerFaint = 0.55,
	innerBright = 0.2,
}
-- A layer button, whose neighbours are close beside it, has a gold ring at its own edge instead: `inside` thick on its
-- face, under its sign and words, so that nothing on the button to press is any fainter than on the rest, and `outside`
-- on its outline, short of the button beside it, with the button's lip between them gold as well. A beat takes it from
-- gold to a deeper one, `deeper` of the way to the lip of a gold button, and it is solid all along: seen through, it went
-- a drab brown. A dark line within it sets it off from a face that is gold itself, as layer 1's is.
local RING = {
	inside = 4,
	outside = 2,
	line = 2,
	deeper = 0.35,
	-- On the button's face: over its shine, and under what is on it (see Pressable).
	zIndex = 5,
}
-- What the glow leaves between it and the edge of the screen.
local EDGE_ROOM = 2
-- How far the arrow's point keeps from what it points at, at the near end of its bob.
local POINT_GAP = HudLayout.ARROW.gap
-- The room the arrow takes up at the edge of the screen, from its middle, as it bobs.
local ARROW_HALF = (ARROW + BOB) / 2

local RING_ROUND = Placed.RING_ROUND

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
	-- and clear of the Shop's window, where a toast goes: one of them at a time, and the toast first, unless there is no
	-- room for that one there. Then it waits by itself, and the line shows meanwhile.
	local function over(): NoticeLane.Lane?
		if
			Store.guide() == nil
			or Store.screen() ~= "shop"
			or Store.cinematic() ~= nil
			or Store.banner() ~= nil
			or NoticeLane.toastFirst(Lane.toast() ~= nil, Lane.current().hidden)
		then
			return nil
		end
		local panel = Viewport.panel()
		if panel == nil then
			return nil
		end
		local lane = NoticeLane.overScreen({
			top = HudLayout.of(compact).top,
			row = look.height,
			outline = Theme.stroke.medium,
			below = panel.top,
			smallest = LEAST_PIXELS / (fullText * Viewport.scale()),
		})
		return if lane.hidden then nil else lane
	end
	-- From where to where it may reach across, over an open screen: past Roblox's buttons, and up to the screen's close
	-- button where the line reaches down beside it.
	local function between(lane: NoticeLane.Lane): (number, number)
		local size, strip, panel = Viewport.size(), Viewport.strip(), Viewport.panel()
		local left, right = BESIDE, size.X - BESIDE
		if strip.height > 0 then
			left, right = strip.left + BESIDE, strip.right - BESIDE
		end
		local foot = lane.tops[1] + (look.height + Theme.stroke.medium) * lane.scale
		if panel and foot > panel.close.top - NoticeLane.CLEAR then
			right = math.min(right, panel.close.left - BESIDE)
		end
		return left, right
	end
	-- A phone's panel of layers opens where the line is, and the glow on a layer says which one it means. A banner that
	-- would lie over the line has the place while it is up.
	local function present(): boolean
		return not Store.layersOpen() and ((Placed.guideShown() and not Placed.guideAside()) or over() ~= nil)
	end
	-- How big it is drawn where it is: smaller where there is little room over the Shop's window.
	local fit = Vide.source(1)
	local scale: UIScale = New("UIScale")({
		Motion.animate({
			Scale = function()
				return if present() then fit() else 0
			end,
		}, function()
			-- Over an open screen it doesn't swing past its size, so that it never touches the window.
			return if over() ~= nil
				then Theme.motion.fade
				elseif present() then Theme.motion.panelIn
				else Theme.motion.panelOut
		end),
	})
	Vide.effect(function()
		Store.guide()
		-- Not over an open screen, where it has no room to grow, nor while it is away.
		if Vide.untrack(Placed.guideShown) and not Vide.untrack(Placed.guideAside) then
			Motion.pop(scale, 1.12)
		end
	end)
	-- Whether it is over an open screen, for the row of chips that would be behind it.
	Vide.effect(function()
		Placed.guideOver(over() ~= nil)
	end)
	Vide.cleanup(function()
		Placed.guideOver(false)
	end)

	-- The words before the button, and after it.
	local function words(): (string, string)
		local guide = shown()
		return Hints.around(if guide then guide.text else "")
	end
	-- The one whose key goes among them, if a key does it as things stand.
	local function action(): string?
		local guide = shown()
		local name = if guide and Hints.hasKey(guide.text) then guide.action else nil
		return if name and Hints.shows(name) then name else nil
	end
	local pad = look.height * 0.45
	-- How wide the words are at full size, with the button among them.
	local function wordsWidth(): number
		local before, after = words()
		local wide = Measure.text(before, fullText) + Measure.text(after, fullText)
		return math.max(if action() then wide + fullText * 2.4 else wide, 1)
	end
	-- How big the words are drawn, so that the line is no wider than its place.
	local function textSize(): number
		local wide = wordsWidth()
		local lane = over()
		if lane then
			local left, right = between(lane)
			local room = (right - left) / lane.scale - 2 * pad
			local least = math.min(LEAST_PIXELS / (lane.scale * Viewport.scale()), fullText)
			return math.max(math.floor(fullText * math.min(room / wide, 1)), least)
		end
		return math.floor(fullText * math.clamp((look.widest - 2 * pad) / wide, SMALLEST, 1))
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
	-- For the pointers at the edge of the screen, which keep clear of the line as wide as it really is.
	Vide.effect(function()
		Placed.guideWidth(if over() == nil then wordsWidth() * textSize() / fullText + 2 * pad else nil)
	end)
	Vide.cleanup(function()
		Placed.guideWidth(nil)
	end)

	-- Where it hangs from: the last place the layout gave it, which it keeps while it leaves. Under the card by its
	-- right corner, or along the top by its middle.
	local corner = Vide.source(Vector2.zero)
	local anchor = Vide.source(Vector2.new(1, 0))
	Vide.effect(function()
		local lane = over()
		local guide = Placed.now().guide
		if lane then
			local left, right = between(lane)
			local width = (wordsWidth() * textSize() / fullText + 2 * pad) * lane.scale
			anchor(Vector2.new(0.5, 0))
			corner(Vector2.new(NoticeLane.across(Viewport.size().X / 2, width, left, right), lane.tops[1]))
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
		KeyHint({ action = action, round = true, size = fullText * 1.1, LayoutOrder = 3 }),
		part(2),
	})
end

-- Whether something can be seen and pressed: on the screen, not scrolled out of sight or behind an open screen. `screen`
-- is a frame that fills the screen: it starts above 0, as places are counted from under Roblox's top bar.
local function isSeen(object: GuiObject, screen: GuiObject): boolean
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
	local from = screen.AbsolutePosition
	local to = from + screen.AbsoluteSize
	return Reachable.check({
		x = middle.X,
		y = middle.Y,
		screen = { x0 = from.X, y0 = from.Y, x1 = to.X, y1 = to.Y },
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
	local note: TextLabel = Label({
		Name = "Note",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Text = "",
		size = NOTE,
		AutomaticSize = Enum.AutomaticSize.XY,
		Visible = false,
		ZIndex = 8,
	})
	local root: Frame = New("Frame")({
		Name = "Finger",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		arrow,
		note,
	})

	-- The glow, and what it is in.
	local glowOn: GuiObject? = nil
	local glow: Frame? = nil
	local outer: Frame? = nil
	local inner: Frame? = nil
	-- A button's glow goes in the part of it that breathes, behind its face, so that it keeps with the button as it
	-- breathes and squashes. Anything else gets it as its first child, behind what is in it.
	local function hostOf(target: GuiObject): (Instance, UDim)
		local body = target:FindFirstChild("Body")
		local breathing = if body then body:FindFirstChild("Breathing") else nil
		local lip = if breathing then breathing:FindFirstChild("Lip") else nil
		local corner = if lip then lip:FindFirstChildOfClass("UICorner") else target:FindFirstChildOfClass("UICorner")
		return breathing or target, if corner then corner.CornerRadius else UDim.new(0, 16)
	end
	local function layer(name: string, grow: number, corner: UDim): Frame
		return New("Frame")({
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, grow, 1, grow),
			BackgroundColor3 = Theme.colors.gold,
			BackgroundTransparency = 1,
			New("UICorner")({
				CornerRadius = if corner.Scale > 0 then corner else UDim.new(0, corner.Offset + grow / 2),
			}),
		})
	end
	-- A layer button's ring: what beats, each with the property that does. Empty for any other glow.
	type Part = { of: any, property: string }
	local ring: { Part } = {}
	local rim: Frame? = nil
	local function edge(where: Enum.BorderStrokePosition, color: Color3, width: number): UIStroke
		return New("UIStroke")({
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			BorderStrokePosition = where,
			Color = color,
			Thickness = width,
		})
	end
	-- A frame at the button's edge, or `inset` in from it, following its corners.
	local function framed(name: string, corner: UDim, inset: number, stroke: UIStroke): Frame
		return New("Frame")({
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -2 * inset, 1, -2 * inset),
			BackgroundTransparency = 1,
			New("UICorner")({
				CornerRadius = if corner.Scale > 0 then corner else UDim.new(0, math.max(corner.Offset - inset, 0)),
			}),
			stroke,
		})
	end
	local function ringIn(target: GuiObject): Frame
		local host, corner = hostOf(target)
		local face = host:FindFirstChild("Face")
		local gold, ink = Theme.colors.gold, Theme.colors.ink
		local onFace = edge(Enum.BorderStrokePosition.Inner, gold, RING.inside)
		table.insert(ring, { of = onFace, property = "Color" })
		if face then
			-- Behind the face: its lip, and the outline.
			local onEdge = edge(Enum.BorderStrokePosition.Outer, gold, RING.outside)
			local behind = framed("GuideRim", corner, 0, onEdge)
			behind.BackgroundTransparency = 0
			behind.Parent = host
			rim = behind
			table.insert(ring, { of = onEdge, property = "Color" })
			table.insert(ring, { of = behind, property = "BackgroundColor3" })
		end
		local made: Frame = New("Frame")({
			Name = "GuideGlow",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = RING.zIndex,
			framed("Ring", corner, 0, onFace),
			framed("Line", corner, RING.inside, edge(Enum.BorderStrokePosition.Inner, ink, RING.line)),
		})
		made.Parent = face or host
		return made
	end
	local function beatRing(beat: number)
		local color = Theme.colors.gold:Lerp(Theme.fills.gold.lip, RING.deeper * (1 - beat))
		for _, one in ring do
			one.of[one.property] = color
		end
	end
	-- How far a glow reaches past each side of what it is round, `reach` at the most: no further than the edge of the
	-- screen, `room` away, as under the slots of a phone's build bar.
	local function reachTo(one: Frame, reach: number, room: HudLayout.Rect)
		local left, right = math.clamp(room.left, 0, reach), math.clamp(room.right, 0, reach)
		local top, bottom = math.clamp(room.top, 0, reach), math.clamp(room.bottom, 0, reach)
		local size = UDim2.new(1, left + right, 1, top + bottom)
		if one.Size ~= size then
			one.Size = size
			one.Position = UDim2.new(0.5, (right - left) / 2, 0.5, (bottom - top) / 2)
		end
	end
	-- With `isRing`, a ring at its own edge instead of a glow round it.
	local function glowAt(target: GuiObject?, isRing: boolean?)
		if target == glowOn then
			return
		end
		if glow then
			glow:Destroy()
		end
		if rim then
			rim:Destroy()
		end
		glow, outer, inner, rim, glowOn = nil, nil, nil, nil, target
		Placed.ringed(if isRing and target == Anchors.get("layers") then "layers" else nil)
		table.clear(ring)
		if target and isRing then
			glow = ringIn(target)
		elseif target then
			local host, corner = hostOf(target)
			local look = if Vide.untrack(Viewport.compact) then GLOW.compact else GLOW.regular
			outer = layer("Outer", look.outer, corner)
			inner = layer("Inner", look.inner, corner)
			glow = New("Frame")({
				Name = "GuideGlow",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 0,
				outer,
				inner,
			});
			(glow :: Frame).Parent = host
		end
	end
	Vide.cleanup(function()
		glowAt(nil)
	end)

	-- Whether something about a point, in design pixels, would lie over a phone's open panel of layers.
	local function isOverPanel(x: number, y: number, wide: number, tall: number): boolean
		if not Vide.untrack(Store.layersOpen) then
			return false
		end
		local panel = Vide.untrack(Placed.now).layers
		return panel ~= nil and EdgeAim.isOver(panel, x, y, wide, tall)
	end

	-- Puts the arrow's point somewhere, in pixels from the root's corner. `turn` is which way it points: 0 is down.
	-- `side` is the edge of the screen it is at, if it is. It doesn't show over the open panel of layers.
	local function aim(x: number, y: number, turn: number, beat: number, side: EdgeAim.Edge?)
		local scale = Viewport.scale()
		local back = math.rad(turn)
		-- Away from what it points at.
		local away = Vector2.new(math.sin(back), -math.cos(back))
		local middle = Vector2.new(x, y) / scale + away * (ARROW / 2 + POINT_GAP + BOB / 2)
		if isOverPanel(middle.X, middle.Y, 2 * ARROW_HALF, 2 * ARROW_HALF) then
			arrow.Visible = false
			return
		end
		local out = away * (ARROW / 2 + POINT_GAP + BOB * beat)
		arrow.AnchorPoint = Vector2.new(0.5, 0.5)
		arrow.Position = UDim2.fromOffset(x / scale + out.X, y / scale + out.Y)
		arrow.Rotation = turn
		arrow.Visible = true
		-- Half way through its bob, for the other pointers to keep off.
		EdgeAim.guide = { x = middle.X, y = middle.Y, half = ARROW_HALF, side = side, at = os.clock() }
	end

	-- Which of its places the arrow at a button has, where it covers nothing else that can be pressed. Not worked out
	-- again for every frame.
	local clearFor: GuiObject? = nil
	local clearAt, clearPlace = -math.huge, nil :: number?
	local function clearOf(
		target: GuiObject,
		places: { HudLayout.Arrow },
		corner: Vector2,
		scale: number,
		isLayer: boolean
	): HudLayout.Arrow?
		local now = os.clock()
		if target ~= clearFor or now - clearAt >= LOOK_SECONDS then
			local buttons: { HudLayout.Rect } = {}
			for _, box in TouchArea.others(target) do
				table.insert(buttons, {
					left = (box.left - corner.X) / scale,
					top = (box.top - corner.Y) / scale,
					right = (box.right - corner.X) / scale,
					bottom = (box.bottom - corner.Y) / scale,
				})
			end
			clearFor, clearAt = target, now
			local place = Vide.untrack(function()
				return Placed.arrowFor(places, buttons, isLayer)
			end)
			clearPlace = if place then table.find(places, place) else nil
		end
		return if clearPlace then places[clearPlace] else nil
	end

	local function frame()
		Placed.arrow = nil
		local beat = if Comfort.still() then 0 else 0.5 + 0.5 * math.sin(os.clock() / BOB_SECONDS * math.pi)
		local size, corner = root.AbsoluteSize, root.AbsolutePosition
		local name = Vide.untrack(Store.guideAnchor)
		local anchor = Vide.untrack(GuidePoint.button)
		local isLayer = name ~= nil and string.match(name, "^floor%d+$") ~= nil
		local isBusy = Vide.untrack(Store.cinematic) ~= nil or Vide.untrack(Store.reveal) ~= nil
		if anchor and isSeen(anchor, root) then
			local around = if name and RING_ROUND[name] then Anchors.get(RING_ROUND[name]) else nil
			local whole = around ~= nil and isSeen(around, root)
			if around and whole then
				anchor = around
			end
			local scale = Viewport.scale()
			local at, span = (anchor.AbsolutePosition - corner) / scale, anchor.AbsoluteSize / scale
			if Vide.untrack(Store.layersOpen) then
				-- What it said by the edge of the screen a moment ago doesn't stay behind over the panel.
				note.Visible = false
			end
			-- One soft glow, or a layer button's ring, brighter and fainter with the beat; its size keeps with what it is in.
			glowAt(anchor, isLayer)
			-- Held still, it is at its brightest.
			beatRing(if Comfort.still() then 1 else beat)
			if outer and inner then
				local look = if Vide.untrack(Viewport.compact) then GLOW.compact else GLOW.regular
				-- A little less than there is, as what it is in breathes.
				local room = {
					left = at.X - EDGE_ROOM,
					top = at.Y - EDGE_ROOM,
					right = size.X / scale - at.X - span.X - EDGE_ROOM,
					bottom = size.Y / scale - at.Y - span.Y - EDGE_ROOM,
				}
				reachTo(outer, look.outer / 2, room)
				reachTo(inner, look.inner / 2, room)
				outer.BackgroundTransparency = GLOW.outerFaint + (GLOW.outerBright - GLOW.outerFaint) * beat
				inner.BackgroundTransparency = GLOW.innerFaint + (GLOW.innerBright - GLOW.innerFaint) * beat
			end
			local places = HudLayout.arrowPlaces(
				{ left = at.X, top = at.Y, right = at.X + span.X, bottom = at.Y + span.Y },
				size.X / scale,
				size.Y / scale
			)
			-- A part's card moves clear of the arrow where it can, and the arrow isn't drawn while it is behind it.
			local place = clearOf(anchor, places, corner, scale, isLayer)
			Placed.arrow = if place then place.box else nil
			local card = Placed.card
			if place and not (card and HudLayout.overlaps(place.box, card)) then
				aim(place.x * scale, place.y * scale, place.turn, beat)
			else
				-- The glow is enough here too: the arrow would hide something the player may want to press.
				arrow.Visible = false
			end
			return
		end
		glowAt(nil)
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
		-- Clear of the HUD, as every pointer at the edge goes: see EdgeAim.
		local scale = Viewport.scale()
		local free = Vide.untrack(function()
			return Placed.free(EDGE_GAP, ARROW_HALF)
		end)
		local placed = EdgeAim.place({ x = way.X, y = way.Y }, free)
		if placed == nil then
			-- No free place for it now.
			return
		end
		-- `placed` is where the arrow's middle goes, and `aim` takes where its point does: ahead of it.
		local ahead = math.rad(placed.turn)
		local reach = ARROW / 2 + POINT_GAP + BOB / 2
		aim(
			(placed.x - math.sin(ahead) * reach) * scale,
			(placed.y + math.cos(ahead) * reach) * scale,
			placed.turn,
			beat,
			placed.side
		)
		local label = Pointer.label()
		if label then
			local wide = Measure.text(label, NOTE)
			local notice = Vide.untrack(function()
				return Lane.newCard(Viewport.size(), Viewport.compact())
			end)
			local at = EdgeAim.label(placed, free, wide, NOTE + 4, LABEL_GAP, notice)
			if at then
				note.Text = label
				note.Position = UDim2.fromOffset(at.x, at.y)
			end
			note.Visible = at ~= nil and not isOverPanel(at.x, at.y, wide, NOTE + 4)
		end
	end
	Vide.cleanup(RunService.PreRender:Connect(FrameProbe.wrap("ui.hud.GuideView", function()
		frame()
		Placed.setArrow(if arrow.Visible then Placed.arrow else nil)
	end)))
	Vide.cleanup(function()
		Placed.setArrow(nil)
	end)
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
