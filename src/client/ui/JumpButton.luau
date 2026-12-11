--!strict
-- Keeps Viewport.jumpButton pointing at Roblox's jump button, so touch buttons can sit beside it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Store = require("../state/Store")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("./Viewport")

-- Where Roblox puts the button, for before it exists. In pixels.
local function expected(width: number, height: number): (Vector2, number)
	if math.min(width, height) <= 500 then
		return Vector2.new(width - 95, height - 90), 70
	end
	return Vector2.new(width - 170, height - 210), 120
end

-- Starts following the button, for a HUD in `gui`. Call inside a Vide scope.
return function(gui: ScreenGui)
	local button = Vide.source(nil :: GuiObject?)
	local moved = Vide.source(0)

	local function found(instance: Instance)
		if instance.Name ~= "JumpButton" or not instance:IsA("GuiObject") then
			return
		end
		local function changed()
			moved(moved() + 1)
		end
		instance:GetPropertyChangedSignal("AbsolutePosition"):Connect(changed)
		instance:GetPropertyChangedSignal("AbsoluteSize"):Connect(changed)
		button(instance)
	end

	local function watch(child: Instance)
		if child.Name == "TouchGui" then
			child.DescendantAdded:Connect(found)
			for _, descendant in child:GetDescendants() do
				found(descendant)
			end
		end
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	playerGui.ChildAdded:Connect(watch)
	for _, child in playerGui:GetChildren() do
		watch(child)
	end

	Vide.effect(function()
		moved()
		if Store.inputMode() ~= "touch" then
			Viewport.jumpButton(nil)
			return
		end
		local scale, size = Viewport.scale(), Viewport.size()
		local position, width = expected(size.X * scale, size.Y * scale)
		local instance = button()
		if instance and instance.AbsoluteSize.X > 0 then
			position, width = instance.AbsolutePosition - gui.AbsolutePosition, instance.AbsoluteSize.X
		end
		Viewport.jumpButton(table.freeze({
			left = position.X / scale,
			top = position.Y / scale,
			width = width / scale,
			height = width / scale,
		}))
	end)
end
