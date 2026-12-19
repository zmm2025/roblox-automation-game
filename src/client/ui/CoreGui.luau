--!strict
-- Moves Roblox's own UI out of the HUD's way.

local GuiService = game:GetService("GuiService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")

-- Chat: smaller than Roblox draws it, in the bottom left corner, and closed until the player opens it with Roblox's own
-- chat button. Open at its full size it covers the menu on the left edge.
local CHAT = { width = 0.7, height = 0.6 }
-- SetCore is not there until Roblox's own scripts have started, and on a slow join Roblox opens chat again after the
-- first close has gone through. So chat is closed whenever it is found open during the first seconds of a session, and
-- left to the player after that.
local CLOSE_FOR_SECONDS = 10
local CLOSE_GAP_SECONDS = 0.25

local function closeChat()
	local started = os.clock()
	while os.clock() - started < CLOSE_FOR_SECONDS do
		pcall(function()
			if StarterGui:GetCore("ChatActive") then
				StarterGui:SetCore("ChatActive", false)
			end
		end)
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
