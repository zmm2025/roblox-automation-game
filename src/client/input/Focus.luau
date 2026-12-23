--!strict
-- A gamepad's way to the HUD's buttons. Select puts Roblox's gamepad selection on the menu down the left edge, at the
-- button of the last menu used, or in build mode on the build bar's More. From there the d-pad and the left stick move
-- it to any button on the HUD (the menu, the gear, the quest cards, the layer buttons, the event's Home and Go, the
-- build bar and its tools), A presses it, and B or Select takes it off again. While it is on, the gamepad's other
-- buttons do nothing in the world: see Actions.enabled.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")

local Anchors = require("../ui/Anchors")
local Store = require("../state/Store")

local Focus = {}

local function hud(): Instance?
	local gui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	return if gui then gui:FindFirstChild("Hud") else nil
end

-- Whether a gamepad could select it now: on the screen, and every frame it is in shown.
local function canSelect(object: GuiObject?): boolean
	if object == nil or not object.Selectable or not object:IsDescendantOf(game) then
		return false
	end
	local at: Instance? = object
	while at and at:IsA("GuiObject") do
		if not (at :: GuiObject).Visible then
			return false
		end
		at = at.Parent
	end
	return true
end

-- Whether the selection is on one of the HUD's buttons.
function Focus.isOnHud(object: GuiObject?): boolean
	local root = hud()
	return object ~= nil and root ~= nil and object:IsDescendantOf(root)
end

-- Where the selection starts.
local function start(): GuiObject?
	if Store.buildActive() then
		local more = Anchors.get("slot8")
		return if canSelect(more) then more else nil
	end
	local first = Anchors.get("menu")
	local rail = if first then first.Parent else nil
	local last = if rail then rail:FindFirstChild(Store.lastScreen()) else nil
	if last and last:IsA("GuiObject") and canSelect(last) then
		return last
	end
	return if canSelect(first) then first else nil
end

function Focus.enter()
	local object = start()
	if object then
		GuiService.SelectedObject = object
	end
end

function Focus.leave()
	if Focus.isOnHud(GuiService.SelectedObject) then
		GuiService.SelectedObject = nil
	end
end

return Focus
