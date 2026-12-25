--!strict
-- A gamepad's way to the HUD's buttons. Select puts Roblox's gamepad selection on the button the guide points at, so that
-- A presses it. When it points at none, it goes on the menu down the left edge, at the button of the last menu used, or
-- in build mode on the build bar's More. From there the d-pad and the left stick move
-- it to any button on the HUD (the menu, the gear, the quest cards, the layer buttons, the event's Home and Go, the
-- build bar and its tools), A presses it, and B or Select takes it off again. While it is on, the gamepad's other
-- buttons do nothing in the world: see Actions.enabled.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")

local Anchors = require("../ui/Anchors")
local GuidePoint = require("../ui/GuidePoint")
local Store = require("../state/Store")

local Focus = {}

-- The ScreenGuis whose selection is their own: the screens, and the Offline Vault, each a SelectionGroup.
local OWN_SELECTION = { Screens = true, Answers = true }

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

-- Whether the selection is on one of the HUD's buttons, or anywhere else outside a screen and the Vault, such as a
-- building's card that the d-pad wandered onto: it is the HUD's selection all the same, and B takes it off.
function Focus.isOnHud(object: GuiObject?): boolean
	local gui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	if object == nil or gui == nil or not object:IsDescendantOf(gui) then
		return false
	end
	local root: Instance = object
	while root.Parent and root.Parent ~= gui do
		root = root.Parent
	end
	return not OWN_SELECTION[root.Name]
end

-- Whether Select goes to the button at `anchor` when it goes where the guide doesn't say: "menu", or in build mode
-- "slot8". For the Select keycap on each, which shows only while pressing it does go there.
function Focus.startsAt(anchor: string): boolean
	local name = GuidePoint.name()
	return name == nil or name == anchor or Anchors.get(name) == nil
end

-- Where the selection starts.
local function start(): GuiObject?
	local pointed = GuidePoint.button()
	if canSelect(pointed) then
		return pointed
	end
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
