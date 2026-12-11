--!strict
-- Parts of the HUD that other code needs to find: where coins fly to, and what a gamepad selects first.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Vide = require(ReplicatedStorage.Packages.Vide)

type Name = "cash" | "order" | "menu"

local Anchors = {}

local instances: { [Name]: GuiObject } = {}

-- A Vide action that registers an instance.
function Anchors.set(name: Name): any
	return Vide.action(function(instance)
		instances[name] = instance :: GuiObject
		Vide.cleanup(function()
			if instances[name] == instance then
				instances[name] = nil :: any
			end
		end)
	end)
end

function Anchors.get(name: Name): GuiObject?
	return instances[name]
end

return Anchors
