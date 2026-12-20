--!strict
-- Turns Actions into Roblox's input actions, and does the ones that belong to the HUD. Other code can listen too:
--   Input.onPressed("Rotate", function() ... end)

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Actions = require("./Actions")
local DevCommands = require(ReplicatedStorage.Shared.dev.DevCommands)
local Store = require("../state/Store")
local Vide = require(ReplicatedStorage.Packages.Vide)

local Input = {}

local contexts: { [string]: InputContext } = {}
local listeners: { [string]: { () -> () } } = {}
local releaseListeners: { [string]: { () -> () } } = {}

-- Calls back when an action's key is pressed, or a button on screen does the same thing.
function Input.onPressed(name: string, callback: () -> ())
	local list = listeners[Actions.find(name).name] or {}
	listeners[name] = list
	table.insert(list, callback)
end

-- Calls back when an action's key is let go.
function Input.onReleased(name: string, callback: () -> ())
	local list = releaseListeners[Actions.find(name).name] or {}
	releaseListeners[name] = list
	table.insert(list, callback)
end

-- Does an action, for buttons on screen.
function Input.press(name: string)
	for _, callback in listeners[name] or {} :: { () -> () } do
		task.spawn(callback)
	end
end

local function addBinding(parent: InputAction, name: string, binding: Actions.Binding)
	local instance = Instance.new("InputBinding")
	instance.Name = name
	instance.KeyCode = binding.key
	if binding.modifier then
		instance.PrimaryModifier = binding.modifier
	end
	instance.Parent = parent
end

local function createContexts(parent: Instance)
	for _, context in Actions.contexts do
		if context.studio and not DevCommands.enabled(RunService) then
			continue
		end
		local instance = Instance.new("InputContext")
		instance.Name = context.name
		instance.Priority = context.priority
		instance.Sink = context.sink
		instance.Enabled = false
		for _, action in context.actions do
			local inputAction = Instance.new("InputAction")
			inputAction.Name = action.name
			inputAction.Type = Enum.InputActionType.Bool
			for _, binding in action.keyboard do
				addBinding(inputAction, "Keyboard", binding)
			end
			for _, binding in action.gamepad do
				addBinding(inputAction, "Gamepad", binding)
			end
			inputAction.Pressed:Connect(function()
				-- Not while typing.
				if UserInputService:GetFocusedTextBox() == nil then
					Input.press(action.name)
				end
			end)
			inputAction.Released:Connect(function()
				for _, callback in releaseListeners[action.name] or {} :: { () -> () } do
					task.spawn(callback)
				end
			end)
			inputAction.Parent = instance
		end
		instance.Parent = parent
		contexts[context.name] = instance
	end
end

local function readInputMode()
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.Touch then
		Store.setInputMode("touch")
	elseif preferred == Enum.PreferredInput.Gamepad then
		Store.setInputMode("gamepad")
	else
		Store.setInputMode("mouse")
	end
end

-- Call once, inside a Vide root.
function Input.start()
	local player = Players.LocalPlayer
	-- A ScreenGui that stays on respawn: a plain folder in PlayerGui is cleared then, and every key with it.
	local folder = Instance.new("ScreenGui")
	folder.Name = "Inputs"
	folder.ResetOnSpawn = false
	createContexts(folder)
	folder.Parent = player:WaitForChild("PlayerGui")

	readInputMode()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(readInputMode)

	Vide.effect(function()
		local screenOpen = Store.screen() ~= nil
		local opening = Store.opening()
		-- The title on joining takes no other keys.
		contexts.Play.Enabled = not opening
		contexts.Title.Enabled = opening
		contexts.Build.Enabled = Store.buildActive() and not screenOpen
		contexts.Menu.Enabled = screenOpen
		contexts.Cinematic.Enabled = Store.finale() ~= nil
		if contexts.Dev then
			contexts.Dev.Enabled = true
		end
	end)

	Input.onPressed("Skip", Store.skipFinale)

	Input.onPressed("OpenMenu", function()
		Store.toggleScreen(Store.lastScreen() :: any)
	end)

	Input.onPressed("OpenSettings", function()
		if Store.screen() == nil then
			Store.openScreen("settings")
		elseif Store.screen() == "settings" and Store.inputMode() ~= "gamepad" then
			Store.closeScreen()
		end
	end)

	Input.onPressed("OpenCodex", function()
		Store.toggleScreen("codex")
	end)

	Input.onPressed("OpenShop", function()
		Store.toggleScreen("shop")
	end)

	Input.onPressed("CloseMenu", Store.closeScreen)
	-- Escape opens Roblox's own menu, so ours gets out of its way, and a tool that is on goes away.
	GuiService.MenuOpened:Connect(function()
		Store.closeScreen()
		if Store.buildActive() and (Store.buildTool() ~= "place" or Store.buildCarry() ~= nil) then
			Input.press("Cancel")
		end
	end)

	Input.onPressed("PreviousSlot", function()
		Store.stepSlot(-1)
	end)
	Input.onPressed("NextSlot", function()
		Store.stepSlot(1)
	end)
end

return Input
