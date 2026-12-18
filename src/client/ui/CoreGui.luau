--!strict
-- Moves Roblox's own UI out of the HUD's way.

local GuiService = game:GetService("GuiService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")

-- Chat: smaller than Roblox draws it, in the bottom left corner, and closed until the player opens it with Roblox's own
-- chat button. Open at its full size it covers the menu on the left edge.
local CHAT = { width = 0.7, height = 0.6 }
-- SetCore is not there until Roblox's own scripts have started.
local CLOSE_TRIES = 20
local CLOSE_GAP_SECONDS = 0.5

local function closeChat()
	for _ = 1, CLOSE_TRIES do
		local ok = pcall(function()
			StarterGui:SetCore("ChatActive", false)
		end)
		if ok then
			return
		end
		task.wait(CLOSE_GAP_SECONDS)
	end
end

return function()
	-- Frees the number keys for the hotbar.
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	-- The player list would cover the order card and the depth gauge.
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	-- Frees a gamepad's Select button for the menu.
	GuiService.AutoSelectGuiEnabled = false

	-- Chat normally goes top left, over the cash.
	local chat = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
	if chat then
		chat.VerticalAlignment = Enum.VerticalAlignment.Bottom
		chat.HorizontalAlignment = Enum.HorizontalAlignment.Left
		chat.WidthScale = CHAT.width
		chat.HeightScale = CHAT.height
	end
	task.spawn(closeChat)
end
