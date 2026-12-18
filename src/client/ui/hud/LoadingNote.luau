--!strict
--# selene: allow(mixed_table)
-- Says that the player's things are on their way, if they're taking a while.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icon = require("../components/Icon")
local Chip = require("../components/Chip")
local Label = require("../components/Label")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Vide = require(ReplicatedStorage.Packages.Vide)

local PATIENCE_SECONDS = 2

return function(): any
	local waited = Vide.source(false)
	task.delay(PATIENCE_SECONDS, function()
		waited(true)
	end)
	return Chip({
		Name = "LoadingNote",
		height = 48,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.2),
		Visible = function()
			-- The title says so itself.
			return waited() and not Store.loaded() and not Store.opening()
		end,
		Icon({ name = "clock", size = 36, LayoutOrder = 1 }),
		Label({
			Text = Strings.save.loading,
			size = 24,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
		}),
	})
end
