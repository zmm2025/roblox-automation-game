--!strict
--# selene: allow(mixed_table)
-- The one small card that says what something is: a building's name, Level and rates, a part's use and keys, an item's
-- name and rarity. See build/Inspect for when it shows and where.

local Facts = require("../../build/Facts")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local New = require("../New")
local Shape = require("../components/Shape")
local Theme = require("../Theme")
local Viewport = require("../Viewport")

-- In design pixels.
-- Narrow enough to sit beside the build bar on a regular screen, at its left edge.
local WIDTH = 300
local ICON = 40
local LINE = 22
local LINE_ICON = 20
-- The most lines it shows. Facts never makes more.
local MOST_LINES = 7
-- Smaller on a phone, where the card would otherwise cover much of the screen.
local COMPACT_SCALE = 0.7

return function(card: () -> Facts.Card?): Frame
	local function line(index: number): Facts.Line?
		local current = card()
		return if current then current.lines[index] else nil
	end

	local rows = {}
	for index = 1, MOST_LINES do
		table.insert(
			rows,
			New("Frame")({
				Name = `Line{index}`,
				BackgroundTransparency = 1,
				LayoutOrder = 10 + index,
				AutomaticSize = Enum.AutomaticSize.Y,
				Size = UDim2.new(1, 0, 0, LINE),
				Visible = function()
					return line(index) ~= nil
				end,
				New("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 6),
				}),
				Icon({
					name = function()
						local current = line(index)
						return if current and current.item then current.item else "coin"
					end,
					size = LINE_ICON,
					LayoutOrder = 1,
					Visible = function()
						local current = line(index)
						return current ~= nil and current.item ~= nil
					end,
				}),
				Label({
					Name = "Words",
					size = 17,
					font = "body",
					LayoutOrder = 2,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextWrapped = true,
					AutomaticSize = Enum.AutomaticSize.Y,
					Size = function()
						local current = line(index)
						local beside = if current and current.item then LINE_ICON + 6 else 0
						return UDim2.new(1, -beside, 0, LINE)
					end,
					Text = function()
						local current = line(index)
						return if current then current.text else ""
					end,
					TextColor3 = function()
						local current = line(index)
						return if current and current.color then Color3.fromHex(current.color) else Theme.colors.white
					end,
				}),
			})
		)
	end

	local function tagColor(): Color3
		local current = card()
		if current and current.rarity and Theme.rarities[current.rarity] then
			return Theme.rarities[current.rarity].color
		end
		return if current and current.tagColor then Color3.fromHex(current.tagColor) else Theme.colors.muted
	end

	-- Sized to what it says, so not a Panel, whose contents fill it.
	return New("Frame")({
		Name = "InspectCard",
		BackgroundColor3 = Theme.colors.white,
		AnchorPoint = Vector2.new(0, 1),
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		-- Never in the way of a click or a tap on the world.
		Active = false,
		Visible = function()
			return card() ~= nil
		end,
		Shape.corner(Theme.radius.medium),
		Shape.fill(Theme.fills.panelDeep),
		Shape.outline(Theme.stroke.medium),
		New("UIScale")({
			Scale = function()
				return Viewport.scale() * (if Viewport.compact() then COMPACT_SCALE else 1)
			end,
		}),
		New("UIPadding")({
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 10),
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, 10),
		}),

		New("UIListLayout")({ SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3) }),
		New("Frame")({
			Name = "Head",
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, ICON),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 8),
			}),
			Icon({
				name = function()
					local current = card()
					return if current and current.icon then current.icon else "coin"
				end,
				size = ICON,
				LayoutOrder = 1,
			}),
			New("Frame")({
				Name = "Names",
				BackgroundTransparency = 1,
				LayoutOrder = 2,
				Size = UDim2.new(1, -ICON - 8, 1, 0),
				Label({
					Name = "Title",
					size = 22,
					TextXAlignment = Enum.TextXAlignment.Left,
					-- The whole height, in the middle, when there's no tag under it.
					Size = function()
						local current = card()
						return UDim2.fromScale(1, if current and current.tag then 0.55 else 1)
					end,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Text = function()
						local current = card()
						return if current then current.title else ""
					end,
				}),
				New("Frame")({
					Name = "Tag",
					BackgroundTransparency = 1,
					Position = UDim2.fromScale(0, 0.58),
					Size = UDim2.fromScale(1, 0.42),
					Visible = function()
						local current = card()
						return current ~= nil and current.tag ~= nil
					end,
					New("UIListLayout")({
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 4),
					}),
					-- A rarity always shows its symbol with its colour.
					Icon({
						name = function()
							local current = card()
							local rarity = current and current.rarity and Theme.rarities[current.rarity]
							return if rarity then rarity.symbol else "circle"
						end,
						size = 15,
						LayoutOrder = 1,
						Visible = function()
							local current = card()
							return current ~= nil and current.rarity ~= nil
						end,
					}),
					Label({
						Name = "Words",
						size = 15,
						font = "bodyHeavy",
						LayoutOrder = 2,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						TextXAlignment = Enum.TextXAlignment.Left,
						TextColor3 = tagColor,
						Text = function()
							local current = card()
							return if current and current.tag then current.tag else ""
						end,
					}),
				}),
			}),
		}),
		rows,
		Label({
			Name = "Foot",
			size = 14,
			font = "body",
			LayoutOrder = 99,
			TextWrapped = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 18),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Theme.colors.muted,
			Visible = function()
				local current = card()
				return current ~= nil and current.foot ~= nil
			end,
			Text = function()
				local current = card()
				return if current and current.foot then current.foot else ""
			end,
		}),
	}) :: Frame
end
