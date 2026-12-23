--!strict
--# selene: allow(mixed_table)
-- What floats over whatever is being built: its price, or why it can't be done and what to do instead. An upgrade's
-- price goes over every card.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FrameProbe = require("../../FrameProbe")
local Label = require("../components/Label")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")
local WorldGui = require("../components/WorldGui")
local WorldLabels = require("../WorldLabels")

local WIDTH = 420
local HEIGHT = 112

-- `at` says where in the world it floats.
return function(at: () -> Vector3): any
	local function price(): number
		local tip = Store.buildTip()
		return if tip then tip.price or 0 else 0
	end
	local function text(): string
		local tip = Store.buildTip()
		return if tip then tip.text or "" else ""
	end

	return WorldGui({
		name = "BuildTip",
		at = at,
		Enabled = function()
			return Store.buildTip() ~= nil
		end,
		-- An upgrade's price is what a click buys, so nothing may cover it.
		order = function()
			return if Store.buildTool() == "upgrade" then Theme.zIndex.preview else Theme.zIndex.world
		end,

		New("Frame")({
			AnchorPoint = Vector2.new(0.5, 1),
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(WIDTH, HEIGHT),
			-- Like the other words in the world, it isn't drawn under the HUD, where it would run into the cash or the
			-- tools: it shows again once the ghost is clear of them.
			Vide.action(function(instance: Instance)
				local words = instance :: Frame
				Vide.cleanup(RunService.PreRender:Connect(FrameProbe.wrap("ui.hud.BuildTip", function()
					local scale = Viewport.scale()
					local wide, tall = 0, 0
					for _, child in words:GetChildren() do
						if child:IsA("TextLabel") and child.Visible then
							wide = math.max(wide, child.TextBounds.X * scale)
							tall += child.AbsoluteSize.Y
						end
					end
					local point = (words.Parent :: Frame).AbsolutePosition
					words.Visible = not WorldLabels.underHud({
						left = point.X - wide / 2,
						top = point.Y - tall,
						right = point.X + wide / 2,
						bottom = point.Y,
					})
				end)))
			end),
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
					return if amount < 0
						then Text.fill(Strings.hud.salePopup, { cash = NumberFormat.cash(-amount) })
						else NumberFormat.cash(amount)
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
			Label({
				Name = "Hint",
				size = 20,
				Size = UDim2.new(1, 0, 0, 24),
				LayoutOrder = 3,
				Visible = function()
					local tip = Store.buildTip()
					return tip ~= nil and tip.hint ~= nil
				end,
				Text = function()
					local tip = Store.buildTip()
					return if tip and tip.hint then tip.hint else ""
				end,
				color = Theme.colors.white,
			}),
		}),
	})
end
