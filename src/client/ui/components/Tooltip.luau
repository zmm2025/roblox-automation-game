--!strict
--# selene: allow(mixed_table)
-- A small label beside whatever the mouse is over or the gamepad has selected. Pressable attaches it to buttons, and
-- one Tooltip.View shows it.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GuidePoint = require("../GuidePoint")
local Label = require("./Label")
local New = require("../New")
local Shape = require("./Shape")
local Store = require("../../state/Store")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")
local FrameProbe = require("../../FrameProbe")

-- The text is kept as given, so one worked out from the game stays up to date while it shows.
-- `mouse` is whether the mouse brought it up, rather than a gamepad's selection. `under` is a panel it goes under.
type Target = { text: string | () -> string?, instance: GuiObject, mouse: boolean, under: GuiObject? }

local GAP = 12
-- How far outside its target the mouse can be before the tooltip goes, in pixels.
local SLACK = 6

local Tooltip = {}

local current = Vide.source(nil :: Target?)
-- For one that goes under a panel: its target's middle and the panel's end, which move while the panel pops up.
local hangsFrom = Vide.source(Vector2.zero)

-- The panels whose buttons' tooltips go under them.
local panels: { [Instance]: boolean } = {}

-- A Vide action for a panel full of buttons: a tooltip beside one of them would cover the others, so it goes under them
-- all.
function Tooltip.goUnder(): any
	return Vide.action(function(object)
		panels[object] = true
		Vide.cleanup(function()
			panels[object] = nil
		end)
	end)
end

local function panelOf(instance: Instance): GuiObject?
	local at = instance.Parent
	while at do
		if panels[at] then
			return at :: GuiObject
		end
		at = at.Parent
	end
	return nil
end

-- Whether the guide's line says what a button is for already: the one the guide points at, where a gamepad's selection
-- starts. A tooltip there would sit half behind the line.
local function isSaid(instance: GuiObject, mouse: boolean): boolean
	return not mouse and Vide.untrack(GuidePoint.button) == instance
end

-- A Vide action that gives an instance a tooltip. Does nothing without any text.
function Tooltip.attach(text: (string | () -> string?)?): any
	return Vide.action(function(object)
		if text == nil then
			return
		end
		local instance = object :: GuiObject

		local function show(mouse: boolean)
			if isSaid(instance, mouse) then
				return
			end
			local value = if type(text) == "function" then text() else text
			if value and Store.inputMode() ~= "touch" then
				current({ text = text, instance = instance, mouse = mouse, under = panelOf(instance) })
			end
		end
		local function hide()
			local target = current()
			if target and target.instance == instance then
				current(nil)
			end
		end

		local connections = {
			instance.MouseEnter:Connect(function()
				show(true)
			end),
			instance.MouseLeave:Connect(hide),
			instance.SelectionGained:Connect(function()
				show(false)
			end),
			instance.SelectionLost:Connect(hide),
		}
		Vide.cleanup(function()
			hide()
			-- They refer to the instance, so while they are connected it is never let go of: Vide only takes what it is
			-- done with out of the game, and doesn't destroy it.
			for _, connection in connections do
				connection:Disconnect()
			end
		end)
	end)
end

-- Says something about a button for a moment, after it was pressed: by touch too, where nothing else brings one up.
function Tooltip.tell(instance: GuiObject, text: string, seconds: number)
	local target: Target = { text = text, instance = instance, mouse = false, under = panelOf(instance) }
	current(target)
	task.delay(seconds, function()
		if Vide.untrack(current) == target then
			current(nil)
		end
	end)
end

-- Whether an instance is drawn: it and everything it is in are visible.
local function isDrawn(instance: GuiObject): boolean
	local at: Instance? = instance
	while at do
		if at:IsA("GuiObject") and not at.Visible then
			return false
		elseif at:IsA("LayerCollector") then
			return at.Enabled
		end
		at = at.Parent
	end
	return false
end

-- Whether the mouse is still over an instance. A button that slides out from under a still mouse gets no MouseLeave.
local function isUnderMouse(instance: GuiObject): boolean
	-- The mouse's place counts Roblox's top bar, and AbsolutePosition doesn't.
	local mouse = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
	local from = instance.AbsolutePosition
	local to = from + instance.AbsoluteSize
	return mouse.X >= from.X - SLACK
		and mouse.X <= to.X + SLACK
		and mouse.Y >= from.Y - SLACK
		and mouse.Y <= to.Y + SLACK
end

-- The middle of a target across, and the end of the panel it is in, in pixels.
local function hang(instance: GuiObject, under: GuiObject): Vector2
	return Vector2.new(
		instance.AbsolutePosition.X + instance.AbsoluteSize.X / 2,
		under.AbsolutePosition.Y + under.AbsoluteSize.Y
	)
end

-- Shows the tooltip, beside its target on the side with more room. Goes in a ScalingRoot.
function Tooltip.View(): any
	local root: GuiObject

	-- A target that has gone, or has moved away from the mouse, takes its tooltip with it.
	local watching = RunService.PreRender:Connect(FrameProbe.wrap("ui.components.Tooltip", function()
		local target = current()
		if target and (not isDrawn(target.instance) or (target.mouse and not isUnderMouse(target.instance))) then
			current(nil)
		elseif target and target.under then
			hangsFrom(hang(target.instance, target.under))
		end
	end))
	-- A click or tap anywhere puts it away: it has done its job, and it mustn't sit over what the click opened. It comes
	-- back only when the mouse comes onto something again.
	local clicked = UserInputService.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if
			kind == Enum.UserInputType.MouseButton1
			or kind == Enum.UserInputType.MouseButton2
			or kind == Enum.UserInputType.Touch
			or input.KeyCode == Enum.KeyCode.ButtonA
		then
			current(nil)
		end
	end)
	Vide.cleanup(function()
		watching:Disconnect()
		clicked:Disconnect()
	end)
	-- Nor does it stay up as a panel opens.
	Vide.effect(function()
		if Store.screen() ~= nil then
			Vide.untrack(function()
				current(nil)
			end)
		end
	end)

	-- Where it goes, and which point of it goes there.
	local function place(): (number, number, number, number)
		local target = current()
		if target == nil then
			return 0, 0, 0, 0
		end
		local scale = Viewport.scale()
		local origin = (root.Parent :: any).AbsolutePosition :: Vector2
		local position = (target.instance.AbsolutePosition - origin) / scale
		local size = target.instance.AbsoluteSize / scale
		local under = target.under
		if under then
			-- Placed again whenever that moves.
			hangsFrom()
			local from = (hang(target.instance, under) - origin) / scale
			return from.X, from.Y + GAP / 2, 0.5, 0
		end
		local onLeft = position.X + size.X / 2 < Viewport.size().X / 2
		local x = if onLeft then position.X + size.X + GAP else position.X - GAP
		return x, position.Y + size.Y / 2, if onLeft then 0 else 1, 0.5
	end

	root = New("Frame")({
		Name = "Tooltip",
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.colors.ink,
		BackgroundTransparency = 0.08,
		Size = UDim2.fromOffset(0, 34),
		Visible = function()
			return current() ~= nil
		end,
		AnchorPoint = function()
			local _, _, across, down = place()
			return Vector2.new(across, down)
		end,
		Position = function()
			local x, y = place()
			return UDim2.fromOffset(x, y)
		end,
		Shape.corner(Theme.radius.small),
		New("UIPadding")({ PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }),
		Label({
			size = Theme.text.small,
			font = "body",
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			Text = function()
				local target = current()
				local text = if target then target.text else ""
				return (if type(text) == "function" then text() else text) or ""
			end,
		}),
	})
	return root
end

return Tooltip
