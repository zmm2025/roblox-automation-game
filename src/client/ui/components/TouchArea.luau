--!strict
-- The unseen part of a button that takes touches round it, for a button drawn too small for a finger: see TouchRule for
-- how big it is, and TouchLook for when it changes. Pressable has one. Any other button that can be drawn under 44
-- points is given one, as a Vide action:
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
local TouchLook = require("../TouchLook")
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
-- And while one is still popping up, or held.
local SOON_SECONDS = 0.05
-- Over everything on the button, or under it all for one with another button on it.
local FRONT = 1000
local BEHIND = -1

type Button = {
	press: Press?,
	area: TextButton?,
	track: TouchLook.Track,
	-- What is pressing it: a finger, or two.
	presses: { InputObject },
}

local buttons: { [GuiObject]: Button } = {}

local function newTrack(): TouchLook.Track
	return { area = nil, tall = nil, settled = nil }
end

-- A press on a button or its area has begun.
local function hold(button: Button, input: InputObject)
	local kind = input.UserInputType
	if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
		if not table.find(button.presses, input) then
			table.insert(button.presses, input)
		end
	end
end

-- Whether a press that began on a button hasn't ended yet, wherever it has moved to.
local function isHeld(button: Button): boolean
	for index = #button.presses, 1, -1 do
		local state = button.presses[index].UserInputState
		if state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			table.remove(button.presses, index)
		end
	end
	return #button.presses > 0
end

local function add(press: Press?): any
	return Vide.action(function(instance)
		local object = instance :: GuiObject
		local button: Button = { press = press, area = nil, track = newTrack(), presses = {} }
		buttons[object] = button
		local began = if press
			then object.InputBegan:Connect(function(input)
				hold(button, input)
			end)
			else nil
		Vide.cleanup(function()
			buttons[object] = nil
			-- What listens to the button and its area refers to them, and would keep them, and the window they are in, for
			-- the rest of the session: see Tooltip.attach.
			if began then
				began:Disconnect()
			end
			if button.area then
				button.area:Destroy()
				button.area = nil
			end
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

-- Where everything else that can be pressed is, in pixels, for what must not cover it: every button that can be seen but
-- one, and what that one is in or has in it. With a screen open, only what is on that screen with it.
function TouchArea.others(than: GuiObject): { TouchRule.Box }
	local boxes: { TouchRule.Box } = {}
	local open = Vide.untrack(Store.screen) ~= nil
	local own = than:FindFirstAncestorWhichIsA("ScreenGui")
	for object in buttons do
		local size = object.AbsoluteSize
		if object == than or size.X <= 1 or size.Y <= 1 then
			continue
		end
		if object:IsDescendantOf(than) or than:IsDescendantOf(object) then
			continue
		end
		local root, inside = sight(object)
		if root == nil or not root:IsA("ScreenGui") or (open and root ~= own) then
			continue
		end
		local seen = TouchRule.cut(boxOf(object), inside)
		if seen then
			table.insert(boxes, seen)
		end
	end
	return boxes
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
	area.InputBegan:Connect(function(input)
		hold(button, input)
		if onBegan and canPress() then
			onBegan(input)
		end
	end)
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

-- Works out every area again, and draws them. Returns whether to look again soon.
local function look(): boolean
	local parts: { TouchLook.Part } = {}
	local objects: { [TouchLook.Part]: GuiObject } = {}
	for object, button in buttons do
		local size = object.AbsoluteSize
		local root: Instance?, inside: TouchRule.Box? = nil, nil
		if size.X > 1 and size.Y > 1 then
			root, inside = sight(object)
		end
		if root == nil then
			-- It has gone, held or not.
			button.track = newTrack()
			hide(button)
			continue
		end
		local part: TouchLook.Part = {
			track = button.track,
			root = root,
			box = boxOf(object),
			inside = inside,
			takes = button.press ~= nil,
			held = isHeld(button),
		}
		objects[part] = object
		table.insert(parts, part)
	end
	-- What is behind an open screen can't be pressed.
	local covered = Vide.untrack(Store.screen) ~= nil or Vide.untrack(Store.vault) ~= nil
	local isSoon = TouchLook.look(parts, covered, function(one, other)
		return objects[one]:IsDescendantOf(objects[other])
	end)
	for _, part in parts do
		local object = objects[part]
		local button = buttons[object]
		local place, press = part.track.area, button.press
		if place and press then
			local area = areaOf(object, button, press)
			area.Position = UDim2.fromScale(place.x, place.y)
			area.Size = UDim2.fromScale(place.width, place.height)
			area.ZIndex = if place.behind then BEHIND else FRONT
			area.Visible = true
		else
			hide(button)
		end
	end
	return isSoon
end

-- Puts every area away but those being pressed. Returns whether none is left.
local function putAway(): boolean
	local isDone = true
	for _, button in buttons do
		if button.track.area and isHeld(button) then
			isDone = false
		else
			button.track.area = nil
			hide(button)
		end
	end
	return isDone
end

-- Keeps the areas up to date for as long as the player plays by touch. Call once, inside a Vide scope.
function TouchArea.start()
	Vide.effect(function()
		if Store.inputMode() ~= "touch" then
			-- One that a mouse is pressing goes when that press ends.
			if not putAway() then
				local waiting: RBXScriptConnection? = nil
				waiting = RunService.Heartbeat:Connect(function()
					if waiting and putAway() then
						waiting:Disconnect()
					end
				end)
				Vide.cleanup(function()
					if waiting then
						waiting:Disconnect()
					end
				end)
			end
			return
		end
		local lookedAt = -math.huge
		local isSoon = false
		local connection = RunService.Heartbeat:Connect(FrameProbe.wrap("ui.components.TouchArea", function()
			local now = os.clock()
			if now - lookedAt >= (if isSoon then SOON_SECONDS else LOOK_SECONDS) then
				lookedAt = now
				isSoon = look()
			end
		end))
		Vide.cleanup(function()
			connection:Disconnect()
		end)
	end)
end

return TouchArea
