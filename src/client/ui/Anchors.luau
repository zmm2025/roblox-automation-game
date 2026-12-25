--!strict
-- Parts of the HUD that other code needs to find: where coins fly to, what a gamepad selects first, and what the guide
-- points at.
--
--   "cash", "order", "menu"     "menu" is the first button of the rail, which opens the shop
--   "build", "done"             the buttons that start and end build mode
--   "place"                     the tick on touch
--   "slot1" to "slot8"          the hotbar
--   "rebuild"                   the Rebuild button over it
--   "floor1" to "floor6"        the layer buttons
--   "eventGo"                   the event chip's button: Go to an event, or Home
--   "tool_Upgrade", ...         the toolbar
--   "buy_core_boost", ...       the shop's buttons

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Vide = require(ReplicatedStorage.Packages.Vide)

local Anchors = {}

local instances: { [string]: GuiObject } = {}

-- A Vide action that registers an instance.
function Anchors.set(name: string): any
	return Vide.action(function(instance)
		instances[name] = instance :: GuiObject
		Vide.cleanup(function()
			if instances[name] == instance then
				instances[name] = nil :: any
			end
		end)
	end)
end

function Anchors.get(name: string): GuiObject?
	return instances[name]
end

return Anchors
