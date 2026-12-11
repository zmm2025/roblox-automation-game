--!strict
--# selene: allow(mixed_table)
-- What floats over whatever is being built: its price, or why it can't be done.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Label = require("../components/Label")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Store = require("../../state/Store")
local Theme = require("../Theme")
local Viewport = require("../Viewport")

local WIDTH = 420
local HEIGHT = 84

-- `part` is where it floats.
return function(part: BasePart): any
	local function price(): number
		local tip = Store.buildTip()
		return if tip then tip.price or 0 else 0
	end
	local function text(): string
		local tip = Store.buildTip()
		return if tip then tip.text or "" else ""
	end

	return New("BillboardGui")({
		Name = "BuildTip",
		Adornee = part,
		AlwaysOnTop = true,
		LightInfluence = 0,
		ResetOnSpawn = false,
		Enabled = function()
			return Store.buildTip() ~= nil
		end,
		Size = function()
			return UDim2.fromOffset(WIDTH * Viewport.scale(), HEIGHT * Viewport.scale())
		end,

		New("Frame")({
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(WIDTH, HEIGHT),
			New("UIScale")({
				Scale = function()
					return Viewport.scale()
				end,
			}),
			New("UIListLayout")({
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Bottom,
				Padding = UDim.new(0, 2),
			}),
			Label({
				Name = "Price",
				size = 34,
				Size = UDim2.new(1, 0, 0, 38),
				LayoutOrder = 1,
				Visible = function()
					return price() ~= 0
				end,
				Text = function()
					local amount = price()
					return if amount < 0 then `+{NumberFormat.cash(-amount)}` else NumberFormat.cash(amount)
				end,
				color = function()
					local amount = price()
					if amount < 0 then
						return Theme.colors.mint
					end
					return if amount > Store.cash() then Theme.colors.danger else Theme.colors.gold
				end,
			}),
			Label({
				Name = "Text",
				size = 25,
				Size = UDim2.new(1, 0, 0, 30),
				LayoutOrder = 2,
				Visible = function()
					return text() ~= ""
				end,
				Text = text,
				color = function()
					local tip = Store.buildTip()
					return if tip and tip.ok then Theme.colors.white else Theme.colors.danger
				end,
			}),
		}),
	})
end
