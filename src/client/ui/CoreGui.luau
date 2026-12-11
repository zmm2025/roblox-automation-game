--!strict
-- Moves Roblox's own UI out of the HUD's way.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")

return function()
	-- Frees the number keys for the hotbar.
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	-- The player list would cover the order card and the depth gauge.
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	-- Frees a gamepad's Select button for the menu.
	GuiService.AutoSelectGuiEnabled = false
	Players.LocalPlayer.DevEnableMouseLock = false

	-- Chat normally goes top left, over the cash.
	local chat = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
	if chat then
		chat.VerticalAlignment = Enum.VerticalAlignment.Bottom
	end
end
