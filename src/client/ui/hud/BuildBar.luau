--!strict
--# selene: allow(mixed_table)
-- Build mode's hotbar, with the tools above it and a line saying what's selected.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require("../../input/Actions")
local Anchors = require("../Anchors")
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
local Theme = require("../Theme")
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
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
	{ action = "ToggleBuild", icon = "check", label = Strings.build.done, fill = Theme.fills.green },
}

-- What the line above the tools says.
local function status(): string
	local tool, part, target = Store.buildTool(), Store.buildPart(), Store.buildTarget()
	if Store.buildCarry() then
		return Strings.build.putDownHint
	elseif tool == "remove" then
		return Strings.build.removeHint
	elseif tool == "move" then
		return Strings.build.moveHint
	elseif tool == "upgrade" then
		return Strings.build.upgradeHint
	elseif part == "belt" then
		return Strings.build.beltDragHint
	elseif part then
		return Wording.building(part)
	elseif target then
		return Wording.tier(target.typeId, target.tier)
	end
	return Strings.build.hotbarHint
end

-- What a tool's button says when a building has been picked.
local function targetLabel(action: string, target: Store.BuildTarget): string?
	if action == "Upgrade" then
		if target.upgrade then
			return NumberFormat.cash(target.upgrade)
		end
		return if Upgrades.isLane(target.typeId) then nil else Strings.selection.maxTier
	elseif action == "Remove" and target.refund > 0 then
		return `+{NumberFormat.cash(target.refund)}`
	elseif action == "Rotate" then
		return Strings.build.copy
	end
	return nil
end

return function(props: Props): any
	local compact = props.compact
	local layout = if compact then COMPACT else REGULAR

	local function moreSlot(): any
		return Pressable({
			Name = `Slot{SLOTS}`,
			Size = UDim2.fromOffset(layout.slot, layout.slotHeight),
			LayoutOrder = SLOTS,
			radius = layout.slot * 0.2,
			lip = if compact then 4 else 6,
			fill = function()
				return if Store.buildSlot() == SLOTS then Theme.fills.gold else Theme.fills.blue
			end,
			onActivated = function()
				Input.press(`Slot{SLOTS}`)
			end,
			modifier = Anchors.set(`slot{SLOTS}`),

			Icon({
				name = function()
					-- What's in hand, if it isn't on the hotbar.
					return if Store.buildSlot() == SLOTS then Store.buildPart() or "more" else "more"
				end,
				size = layout.icon,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0.5, -layout.cost * 0.4),
			}),
			Label({
				Text = Strings.build.moreSlot,
				size = layout.cost,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, if compact then 2 else -1),
				Size = UDim2.new(1, 0, 0, layout.cost + 4),
				ZIndex = 3,
			}),
			KeyHint({
				action = `Slot{SLOTS}`,
				size = layout.key,
				Position = UDim2.fromOffset(-6, -6),
				ZIndex = 4,
			}),
		})
	end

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
			breathe = function()
				local current = slot()
				return current ~= nil
					and current.unlocked
					and current.cost <= Store.cash()
					and Store.buildActive()
					and Store.buildPart() == nil
					and Store.buildTool() == "place"
			end,
			fill = function()
				if locked() then
					return Theme.fills.disabled
				end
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
				Input.press(`Slot{index}`)
			end,
			modifier = Anchors.set(`slot{index}`),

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
	for index = 1, SLOTS - 1 do
		table.insert(slots, hotbarSlot(index))
	end
	table.insert(slots, moreSlot())
	for index, tool in TOOLS do
		table.insert(
			tools,
			IconButton({
				Name = tool.action,
				icon = function()
					return if tool.action == "Rotate" and Store.buildTarget() then "copy" else tool.icon
				end,
				size = layout.tool,
				label = function()
					local target = Store.buildTarget()
					local special = if target then targetLabel(tool.action, target) else nil
					return special or (if compact then "" else tool.label)
				end,
				labelSize = if compact then 12 else 16,
				LayoutOrder = index,
				modifier = Anchors.set(if tool.action == "ToggleBuild" then "done" else `tool_{tool.action}`),
				fill = function()
					return if tool.tool and Store.buildTool() == tool.tool then Theme.fills.gold else tool.fill
				end,
				strokeColor = function()
					return if tool.tool and Store.buildTool() == tool.tool then Theme.colors.white else Theme.colors.ink
				end,
				onActivated = function()
					Input.press(if tool.action == "Rotate" and Store.buildTarget() then "Copy" else tool.action)
				end,
				Visible = function()
					if Store.inputMode() ~= "touch" then
						return true
					end
					-- On touch the hammer turns into Done, and there's a bigger button to rotate with.
					return tool.action ~= "ToggleBuild" and (tool.action ~= "Rotate" or Store.buildTarget() ~= nil)
				end,
				KeyHint({
					action = tool.action,
					size = layout.key - 2,
					Position = UDim2.fromOffset(-6, -8),
					ZIndex = 6,
					Visible = function()
						return tool.action ~= "Rotate" or Store.buildTarget() == nil
					end,
				}),
				if tool.action == "Rotate"
					then KeyHint({
						action = "Copy",
						size = layout.key - 2,
						Position = UDim2.fromOffset(-6, -8),
						ZIndex = 6,
						Visible = function()
							return Store.buildTarget() ~= nil
						end,
					})
					else nil,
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
