--!strict
-- The unseen part of a button that takes touches round it, for a button drawn too small for a finger: see TouchRule for
-- how big it is. Pressable has one. Any other button that can be drawn under 44 points is given one, as a Vide action:
--   New "TextButton" { Size = ..., Activated = press, TouchArea.attach({ onActivated = press }) }
-- A button that lays out what is in it with a list, or is sized by it, holds that in a frame of its own, so that the
-- area isn't laid out too. A button that is always big enough, with small ones near it, says that it is one with
-- TouchArea.mark(), so that no area reaches over it. By mouse and gamepad there are no areas.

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

type Button = { press: Press?, area: TextButton? }

local buttons: { [GuiObject]: Button } = {}

local function add(press: Press?): any
	return Vide.action(function(instance)
		local object = instance :: GuiObject
		buttons[object] = { press = press, area = nil }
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
	-- Behind the button it is for.
	area.ZIndex = -1
	area.Activated:Connect(press.onActivated)
	if press.onBegan then
		area.InputBegan:Connect(press.onBegan)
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

local function hide(button: Button)
	if button.area then
		button.area.Visible = false
	end
end

local function boxOf(object: GuiObject): TouchRule.Box
	local at, size = object.AbsolutePosition, object.AbsoluteSize
	return { left = at.X, top = at.Y, right = at.X + size.X, bottom = at.Y + size.Y }
end

-- The ScreenGui it is in, if it can be seen, and what cuts it off there.
local function sight(object: GuiObject): (Instance?, TouchRule.Box?)
	local inside: TouchRule.Box? = nil
	local at: Instance? = object
	while at do
		if at:IsA("GuiObject") then
			if not at.Visible then
				return nil, nil
			end
			if at ~= object and (at.ClipsDescendants or at:IsA("CanvasGroup")) then
				local box = boxOf(at)
				inside = if inside
					then {
						left = math.max(inside.left, box.left),
						top = math.max(inside.top, box.top),
						right = math.min(inside.right, box.right),
						bottom = math.min(inside.bottom, box.bottom),
					}
					else box
			end
		elseif at:IsA("LayerCollector") then
			return if at.Enabled then at else nil, inside
		end
		at = at.Parent
	end
	return nil, nil
end

type Seen = {
	object: GuiObject,
	button: Button,
	root: Instance,
	box: TouchRule.Box,
	inside: TouchRule.Box?,
}

local function look()
	local seen: { Seen } = {}
	for object, button in buttons do
		local size = object.AbsoluteSize
		local root: Instance?, inside: TouchRule.Box? = nil, nil
		if size.X > 1 and size.Y > 1 then
			root, inside = sight(object)
		end
		if root then
			table.insert(seen, { object = object, button = button, root = root, box = boxOf(object), inside = inside })
		else
			hide(button)
		end
	end
	-- What is behind an open screen can't be pressed, so it holds back nothing on the screen.
	local covered = Vide.untrack(Store.screen) ~= nil or Vide.untrack(Store.vault) ~= nil
	for _, one in seen do
		local press = one.button.press
		if press == nil then
			continue
		end
		local drawn = one.box
		if not TouchRule.isSmall(drawn) then
			hide(one.button)
			continue
		end
		local others: { TouchRule.Box } = {}
		for _, other in seen do
			if other ~= one and (other.root == one.root or not covered) then
				table.insert(others, other.box)
			end
		end
		local inside = one.inside
		if inside == nil and one.root:IsA("ScreenGui") then
			local at, size = one.root.AbsolutePosition, one.root.AbsoluteSize
			inside = { left = at.X, top = at.Y, right = at.X + size.X, bottom = at.Y + size.Y }
		end
		local box = TouchRule.area(drawn, others, inside)
		local wide, tall = drawn.right - drawn.left, drawn.bottom - drawn.top
		local area = areaOf(one.object, one.button, press)
		area.Position = UDim2.fromScale((box.left - drawn.left) / wide, (box.top - drawn.top) / tall)
		area.Size = UDim2.fromScale((box.right - box.left) / wide, (box.bottom - box.top) / tall)
		area.Visible = true
	end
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
		local connection = RunService.Heartbeat:Connect(FrameProbe.wrap("ui.components.TouchArea", function()
			local now = os.clock()
			if now - lookedAt >= LOOK_SECONDS then
				lookedAt = now
				look()
			end
		end))
		Vide.cleanup(function()
			connection:Disconnect()
		end)
	end)
end

return TouchArea
