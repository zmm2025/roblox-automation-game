--!strict
-- The unseen part of a button that takes touches round it, for a button drawn too small for a finger: see TouchRule for
-- how big it is. Pressable has one. Any other button that can be drawn under 44 points is given one, as a Vide action:
--   New "TextButton" { Size = ..., Activated = press, TouchArea.attach({ onActivated = press }) }
-- A button that lays out what is in it with a list, or is sized by it, holds that in a frame of its own, so that the
-- area isn't laid out too. A button that is always big enough, with small ones near it, says that it is one with
-- TouchArea.mark(), so that no area reaches over it. By mouse and gamepad there are no areas.
-- An area lies over the button as well as round it, so that a finger that comes down on one and slides onto the other
-- before it lifts is still one press of one thing.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FrameProbe = require("../../FrameProbe")
local Store = require("../../state/Store")
local TouchRule = require("../TouchRule")
local Vide = require(ReplicatedStorage.Packages.Vide)

export type Press = {
	onActivated: () -> (),
	-- As a press on the area begins.
	onBegan: ((InputObject) -> ())?,
	-- With how the area is being pressed, for a button that shows it.
	onState: ((Enum.GuiState) -> ())?,
}

local TouchArea = {}

-- The area's name, for the measuring script.
TouchArea.NAME = "TouchArea"

-- How often the areas are worked out again, as buttons come and go. They move with their buttons in between.
local LOOK_SECONDS = 0.2
-- And while one is still popping up.
local SOON_SECONDS = 0.05
-- How much a button's height can change, as a share of it, between one look and the next for it to count as still, and
-- from the height it came to rest at.
local STILL = 0.005
local BREATH = 0.06
-- Over everything on the button, or under it all for one with another button on it.
local FRONT = 1000
local BEHIND = -1

type Button = {
	press: Press?,
	area: TextButton?,
	-- How tall it was at the last look, and how tall it came to rest at, once it has.
	tall: number?,
	settled: number?,
}

local buttons: { [GuiObject]: Button } = {}

local function add(press: Press?): any
	return Vide.action(function(instance)
		local object = instance :: GuiObject
		buttons[object] = { press = press, area = nil, tall = nil, settled = nil }
		Vide.cleanup(function()
			buttons[object] = nil
		end)
	end)
end

-- Gives a button an area for as long as it is drawn too small.
function TouchArea.attach(press: Press): any
	return add(press)
end

-- Counts a button as one that no other's area may reach over.
function TouchArea.mark(): any
	return add(nil)
end

local function hide(button: Button)
	local area, press = button.area, button.press
	if area and area.Visible then
		area.Visible = false
		if press and press.onState then
			press.onState(Enum.GuiState.Idle)
		end
	end
end

local function boxOf(object: GuiObject): TouchRule.Box
	local at, size = object.AbsolutePosition, object.AbsoluteSize
	return { left = at.X, top = at.Y, right = at.X + size.X, bottom = at.Y + size.Y }
end

-- The ScreenGui it is in, if it can be seen, and what cuts it off there: the lists it is in, and the screen.
local function sight(object: GuiObject): (Instance?, TouchRule.Box?)
	local inside: TouchRule.Box? = nil
	local at: Instance? = object
	while at do
		if at:IsA("GuiObject") then
			if not at.Visible then
				return nil, nil
			end
			if at ~= object and (at.ClipsDescendants or at:IsA("CanvasGroup")) then
				inside = TouchRule.both(boxOf(at), inside)
			end
		elseif at:IsA("LayerCollector") then
			if at:IsA("ScreenGui") then
				local from, size = at.AbsolutePosition, at.AbsoluteSize
				inside = TouchRule.both(
					{ left = from.X, top = from.Y, right = from.X + size.X, bottom = from.Y + size.Y },
					inside
				)
			end
			return if at.Enabled then at else nil, inside
		end
		at = at.Parent
	end
	return nil, nil
end

local function areaOf(object: GuiObject, button: Button, press: Press): TextButton
	local made = button.area
	if made then
		return made
	end
	local area = Instance.new("TextButton")
	area.Name = TouchArea.NAME
	area.Text = ""
	area.AutoButtonColor = false
	area.BackgroundTransparency = 1
	area.Selectable = false
	-- A list can have been scrolled since the last look. What can't be seen isn't pressed.
	local function canPress(): boolean
		local root, inside = sight(object)
		return root ~= nil and TouchRule.inSight(boxOf(object), inside) ~= nil
	end
	area.Activated:Connect(function()
		if canPress() then
			press.onActivated()
		end
	end)
	local onBegan = press.onBegan
	if onBegan then
		area.InputBegan:Connect(function(input)
			if canPress() then
				onBegan(input)
			end
		end)
	end
	local onState = press.onState
	if onState then
		area:GetPropertyChangedSignal("GuiState"):Connect(function()
			onState(area.GuiState)
		end)
	end
	area.Parent = object
	button.area = area
	return area
end

type Seen = {
	object: GuiObject,
	button: Button,
	root: Instance,
	box: TouchRule.Box,
	-- What can be seen of it.
	shown: TouchRule.Box,
	inside: TouchRule.Box?,
}

-- Whether a button is drawn at the size it will keep. While it pops up, an area worked out from it would be far too big
-- by the time it is done. A slow breath, a little up and down, is no reason to wait.
local function isSettled(button: Button, tall: number): boolean
	local before = button.tall
	button.tall = tall
	if TouchRule.isSame(button.settled, tall, BREATH) then
		return true
	end
	button.settled = if TouchRule.isSame(before, tall, STILL) then tall else nil
	return button.settled ~= nil
end

-- Works out every area again. Returns whether something is still popping up, and has to be looked at again soon.
local function look(): boolean
	local seen: { Seen } = {}
	local isPopping = false
	for object, button in buttons do
		local size = object.AbsoluteSize
		local root: Instance?, inside: TouchRule.Box? = nil, nil
		if size.X > 1 and size.Y > 1 then
			root, inside = sight(object)
		end
		if root == nil then
			button.settled, button.tall = nil, nil
			hide(button)
			continue
		end
		local box = boxOf(object)
		local shown = TouchRule.cut(box, inside)
		if not isSettled(button, size.Y) then
			isPopping = true
			hide(button)
		elseif shown == nil then
			hide(button)
		end
		if shown then
			table.insert(
				seen,
				{ object = object, button = button, root = root, box = box, shown = shown, inside = inside }
			)
		end
	end
	-- What is behind an open screen can't be pressed, so it holds back nothing on the screen.
	local covered = Vide.untrack(Store.screen) ~= nil or Vide.untrack(Store.vault) ~= nil
	for _, one in seen do
		local press, drawn = one.button.press, one.box
		if press == nil or one.button.settled == nil then
			continue
		elseif not TouchRule.isSmall(drawn) then
			hide(one.button)
			continue
		end
		local others: { TouchRule.Box } = {}
		local holdsOne = false
		for _, other in seen do
			if other ~= one and (other.root == one.root or not covered) then
				table.insert(others, other.shown)
				holdsOne = holdsOne or other.object:IsDescendantOf(one.object)
			end
		end
		local box = TouchRule.area(drawn, others, one.inside)
		if box == nil then
			hide(one.button)
			continue
		end
		local wide, tall = drawn.right - drawn.left, drawn.bottom - drawn.top
		local area = areaOf(one.object, one.button, press)
		area.Position = UDim2.fromScale((box.left - drawn.left) / wide, (box.top - drawn.top) / tall)
		area.Size = UDim2.fromScale((box.right - box.left) / wide, (box.bottom - box.top) / tall)
		area.ZIndex = if holdsOne then BEHIND else FRONT
		area.Visible = true
	end
	return isPopping
end

-- Keeps the areas up to date for as long as the player plays by touch. Call once, inside a Vide scope.
function TouchArea.start()
	Vide.effect(function()
		if Store.inputMode() ~= "touch" then
			for _, button in buttons do
				hide(button)
			end
			return
		end
		local lookedAt = -math.huge
		local isPopping = false
		local connection = RunService.Heartbeat:Connect(FrameProbe.wrap("ui.components.TouchArea", function()
			local now = os.clock()
			if now - lookedAt >= (if isPopping then SOON_SECONDS else LOOK_SECONDS) then
				lookedAt = now
				isPopping = look()
			end
		end))
		Vide.cleanup(function()
			connection:Disconnect()
		end)
	end)
end

return TouchArea
