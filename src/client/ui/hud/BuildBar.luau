--!strict
--# selene: allow(mixed_table)
-- Build mode's hotbar, with the tools above it and a line saying what's selected.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require("../../input/Actions")
local Icon = require("../components/Icon")
local IconButton = require("../components/IconButton")
local Input = require("../../input/Input")
local KeyHint = require("../components/KeyHint")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Pressable = require("../components/Pressable")
local Props = require("../Props")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local StringsPending = require(ReplicatedStorage.Shared.content.StringsPending)
local Theme = require("../Theme")
local Wording = require("../Wording")

export type Props = {
	compact: boolean,
	[any]: any,
}

local SLOTS = Actions.slotCount

local REGULAR = {
	slot = 82,
	slotHeight = 92,
	gap = 10,
	tool = 64,
	toolGap = 12,
	status = 26,
	icon = 52,
	cost = 18,
	key = 24,
}
local COMPACT = {
	slot = 50,
	slotHeight = 54,
	gap = 4,
	tool = 50,
	toolGap = 7,
	status = 17,
	icon = 30,
	cost = 12,
	key = 14,
}

type ToolButton = {
	action: string,
	icon: string,
	label: string,
	fill: Theme.Fill,
	-- The tool it turns on, if it's one that stays on.
	tool: Store.Tool?,
}

local TOOLS: { ToolButton } = {
	{ action = "Rotate", icon = "rotate", label = Strings.build.rotate, fill = Theme.fills.blue },
	{ action = "Move", icon = "move", label = Strings.build.move, fill = Theme.fills.blue, tool = "move" },
	{ action = "Upgrade", icon = "upgrade", label = Strings.build.upgrade, fill = Theme.fills.pink, tool = "upgrade" },
	{ action = "Remove", icon = "trash", label = Strings.build.remove, fill = Theme.fills.red, tool = "remove" },
	{ action = "Undo", icon = "undo", label = Strings.build.undo, fill = Theme.fills.purple },
	{ action = "ToggleBuild", icon = "check", label = StringsPending.build.done, fill = Theme.fills.green },
}

-- What the line above the tools says.
local function status(): string
	local tool = Store.buildTool()
	if tool == "remove" then
		return Strings.build.removeMode
	elseif tool == "move" then
		return Strings.build.move
	elseif tool == "upgrade" then
		return Strings.build.upgrade
	end
	local index = Store.buildSlot()
	local slot = if index then Store.hotbar()[index] else nil
	return if slot then Wording.building(slot.buildingId) else Strings.build.hotbarHint
end

return function(props: Props): any
	local compact = props.compact
	local layout = if compact then COMPACT else REGULAR

	local function hotbarSlot(index: number): any
		local function slot(): Store.HotbarSlot?
			return Store.hotbar()[index]
		end
		local function selected(): boolean
			return Store.buildSlot() == index
		end
		local function locked(): boolean
			local current = slot()
			return current == nil or not current.unlocked
		end

		return Pressable({
			Name = `Slot{index}`,
			Size = UDim2.fromOffset(layout.slot, layout.slotHeight),
			LayoutOrder = index,
			radius = layout.slot * 0.2,
			lip = if compact then 4 else 6,
			disabled = locked,
			fill = function()
				return if selected() then Theme.fills.gold else Theme.fills.panel
			end,
			strokeColor = function()
				return if selected() then Theme.colors.white else Theme.colors.ink
			end,
			tooltip = function()
				local current = slot()
				return if current then Wording.building(current.buildingId) else nil
			end,
			onActivated = function()
				Store.selectSlot(if selected() then nil else index)
			end,
			modifier = nil,

			New("Frame")({
				Name = "Picture",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0.5, -layout.cost * 0.4),
				Size = UDim2.fromOffset(layout.icon, layout.icon),
				New("UIScale")({
					Motion.animate({
						Scale = function()
							return if selected() then 1.15 else 1
						end,
					}, Theme.motion.release),
				}),
				Icon({
					name = function()
						local current = slot()
						return if current and current.unlocked then current.buildingId else "lock"
					end,
					size = layout.icon,
				}),
			}),
			Label({
				Name = "Cost",
				size = layout.cost,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, if compact then 2 else -1),
				Size = UDim2.new(1, 0, 0, layout.cost + 4),
				ZIndex = 3,
				Text = function()
					local current = slot()
					if current == nil or not current.unlocked then
						return ""
					end
					return if current.cost > 0 then NumberFormat.cash(current.cost) else Strings.build.free
				end,
				color = function()
					local current = slot()
					if current and current.cost > Store.cash() then
						return Theme.colors.danger
					end
					return if current and current.cost == 0 then Theme.colors.mint else Theme.colors.white
				end,
			}),
			KeyHint({
				action = `Slot{index}`,
				size = layout.key,
				Position = UDim2.fromOffset(-6, -6),
				ZIndex = 4,
			}),
		})
	end

	local slots, tools = {}, {}
	for index = 1, SLOTS do
		table.insert(slots, hotbarSlot(index))
	end
	for index, tool in TOOLS do
		table.insert(
			tools,
			IconButton({
				Name = tool.action,
				icon = tool.icon,
				size = layout.tool,
				label = if compact then nil else tool.label,
				labelSize = 16,
				LayoutOrder = index,
				fill = function()
					return if tool.tool and Store.buildTool() == tool.tool then Theme.fills.gold else tool.fill
				end,
				strokeColor = function()
					return if tool.tool and Store.buildTool() == tool.tool then Theme.colors.white else Theme.colors.ink
				end,
				onActivated = function()
					Input.press(tool.action)
				end,
				-- On touch the hammer turns into Done.
				Visible = function()
					return tool.action ~= "ToggleBuild" or Store.inputMode() ~= "touch"
				end,
				KeyHint({
					action = tool.action,
					size = layout.key - 2,
					Position = UDim2.fromOffset(-6, -8),
					ZIndex = 6,
				}),
			})
		)
	end

	local function row(name: string, height: number, gap: number, rowProps: { [any]: any }): any
		return New("Frame")(Props.forward(rowProps, {
			Name = name,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, height),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, gap),
			}),
			Props.children(rowProps),
		}))
	end

	local toolsTop = layout.status + (if compact then 6 else 14)
	local slotsTop = toolsTop + layout.tool + (if compact then 8 else 18)
	return New("Frame")(Props.forward(props, {
		Name = "BuildBar",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(layout.slot * SLOTS + layout.gap * (SLOTS - 1), slotsTop + layout.slotHeight),

		Label({
			Name = "Status",
			Text = status,
			size = layout.status,
			color = function()
				return if Store.buildTool() == "remove" then Theme.colors.danger else Theme.colors.white
			end,
			Size = UDim2.new(1, 0, 0, layout.status),
		}),
		row("Tools", layout.tool, layout.toolGap, { Position = UDim2.fromOffset(0, toolsTop), tools }),
		row("Slots", layout.slotHeight, layout.gap, { Position = UDim2.fromOffset(0, slotsTop), slots }),
	}))
end
