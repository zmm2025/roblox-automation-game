--!strict
--# selene: allow(mixed_table)
-- Everything there is to build, in groups.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icon = require("../components/Icon")
local Label = require("../components/Label")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Pressable = require("../components/Pressable")
local ScrollBox = require("../components/ScrollBox")
local Quote = require(script.Parent.Parent.Parent.build.Quote)
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")
local Wording = require("../Wording")

local GROUPS = { "production", "logistics", "special" }

local REGULAR = { width = 132, height = 150, gap = 14, icon = 70, name = 18, cost = 22, heading = 26, padding = 22 }
local COMPACT = { width = 92, height = 100, gap = 8, icon = 44, name = 13, cost = 15, heading = 17, padding = 12 }

return function(): any
	local layout = if Vide.untrack(Viewport.compact) then COMPACT else REGULAR

	local function tile(id: string, order: number): any
		local function part(): Store.HotbarSlot?
			for _, entry in Store.parts() do
				if entry.buildingId == id then
					return entry
				end
			end
			return nil
		end
		local function isLocked(): boolean
			local entry = part()
			return entry == nil or not entry.unlocked
		end
		return Pressable({
			Name = id,
			Size = UDim2.fromOffset(layout.width, layout.height),
			LayoutOrder = order,
			radius = layout.width * 0.16,
			disabled = isLocked,
			fill = function()
				return if Store.buildPart() == id then Theme.fills.gold else Theme.fills.purple
			end,
			onActivated = function()
				Store.holdPart(id)
			end,
			modifier = nil,

			Icon({
				name = function()
					return if isLocked() then "lock" else id
				end,
				size = layout.icon,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 6),
			}),
			Label({
				Text = Wording.building(id),
				size = layout.name,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -layout.cost - 6),
				Size = UDim2.new(1, -4, 0, layout.name + 2),
			}),
			Label({
				Text = function()
					local entry = part()
					if entry == nil or not entry.unlocked then
						return ""
					end
					return if entry.cost > 0 then NumberFormat.cash(entry.cost) else Strings.build.free
				end,
				color = function()
					local entry = part()
					return if entry and entry.cost > Store.cash() then Theme.colors.danger else Theme.colors.mint
				end,
				size = layout.cost,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -2),
				Size = UDim2.new(1, 0, 0, layout.cost + 2),
			}),
		})
	end

	local groups = {}
	for groupIndex, group in GROUPS do
		local tiles = {}
		for order, id in Quote.parts do
			if Quote.group(id) == group then
				table.insert(tiles, tile(id, order))
			end
		end
		table.insert(
			groups,
			New("Frame")({
				Name = group,
				BackgroundTransparency = 1,
				AutomaticSize = Enum.AutomaticSize.Y,
				Size = UDim2.fromScale(1, 0),
				LayoutOrder = groupIndex,
				New("UIListLayout")({ SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }),
				Label({
					Text = (Strings.build.menu :: any)[group],
					size = layout.heading,
					color = Theme.colors.gold,
					Size = UDim2.new(1, 0, 0, layout.heading + 4),
					TextXAlignment = Enum.TextXAlignment.Left,
					LayoutOrder = 1,
				}),
				New("Frame")({
					Name = "Tiles",
					BackgroundTransparency = 1,
					AutomaticSize = Enum.AutomaticSize.Y,
					Size = UDim2.fromScale(1, 0),
					LayoutOrder = 2,
					New("UIGridLayout")({
						CellSize = UDim2.fromOffset(layout.width, layout.height),
						CellPadding = UDim2.fromOffset(layout.gap, layout.gap),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					tiles,
				}),
			})
		)
	end

	-- Set in from the window's edges by its own padding, so that the scroll bar and what it clips stay inside the
	-- window's rounded corners.
	local inset = ScrollBox.inset(layout.padding)
	local edge = layout.padding - inset
	return ScrollBox.View({
		Name = "BuildMenuBox",
		radius = layout.padding,
		thickness = 6,
		barColor = Theme.colors.gold,
		-- The window's own colour where the box's edges are.
		fade = {
			top = Theme.fills.panel.top:Lerp(Theme.fills.panel.bottom, 0.15),
			bottom = Theme.fills.panel.bottom:Lerp(Theme.fills.panel.top, 0.05),
		},
		Position = UDim2.fromOffset(edge, edge),
		Size = UDim2.new(1, -edge * 2, 1, -edge * 2),
		pad = { right = 4 },
		-- A heading comes first, so no button's outline reaches the top, and the scroll bar stays clear of the title.
		bleed = { top = Theme.stroke.thick },
		frame = { Name = "BuildMenu" },
		New("UIListLayout")({
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, layout.gap),
		}),
		groups,
	})
end
