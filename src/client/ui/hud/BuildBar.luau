--!strict
--# selene: allow(mixed_table)
-- Build mode's bar, in one row along the bottom: the tools beside the hotbar, and over them one line saying what's
-- selected. On a phone the tools go in the menu's place instead (BuildBar.Tools), so the bar stays one short row. A tool
-- that is on is unmistakable: its button takes the tool's colour with a white outline while the others stay plain, the
-- line over the bar takes the same colour and names the tool, with a Stop button at its end, and with a mouse a small
-- tag in that colour follows the pointer (see BuildCursor). Every tool goes on and off the same way: its button or key
-- turns it on, and the same again, Stop, right-click, Q or B turns it off (see build/ToolKeys). HudLayout says how big
-- it all is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require("../../input/Actions")
local Anchors = require("../Anchors")
local HudLayout = require("../HudLayout")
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
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local Wording = require("../Wording")

export type Props = {
	compact: boolean,
	[any]: any,
}

local SLOTS = Actions.slotCount

local REGULAR = { status = 17, icon = 46, cost = 16, key = 22, label = 12 }
local COMPACT = { status = 12, icon = 28, cost = 11, key = 13, label = 11 }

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
	{ action = "Clear", icon = "broom", label = Strings.build.clear, fill = Theme.fills.blue, tool = "clear" },
	{ action = "Undo", icon = "undo", label = Strings.build.undo, fill = Theme.fills.purple },
	{ action = "ToggleBuild", icon = "check", label = Strings.build.done, fill = Theme.fills.green },
}

local BuildBar = {}

-- The tool that is on, if one is: its button's entry.
function BuildBar.mode(): ToolButton?
	local tool = Store.buildTool()
	if tool == "place" or Store.buildCarry() ~= nil then
		return nil
	end
	for _, button in TOOLS do
		if button.tool == tool then
			return button
		end
	end
	return nil
end

-- What the line over the bar says.
local function status(): string
	local part, target = Store.buildPart(), Store.buildTarget()
	local mode = BuildBar.mode()
	if Store.buildCarry() then
		return Strings.build.putDownHint
	elseif mode then
		local hint = if mode.tool == "remove"
			then Strings.build.removeHint
			elseif mode.tool == "move" then Strings.build.moveHint
			elseif mode.tool == "clear" then Strings.build.clearHint
			else Strings.build.upgradeHint
		return Text.fill(Strings.build.modeLine, { tool = mode.label, hint = hint })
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
		return if Upgrades.isLane(target.typeId) then nil else Strings.build.offer.top
	elseif action == "Remove" and target.refund > 0 then
		return `+{NumberFormat.cash(target.refund)}`
	elseif action == "Rotate" then
		return Strings.build.copy
	end
	return nil
end

local function toolButtons(compact: boolean): { any }
	local layout = if compact then COMPACT else REGULAR
	local look = HudLayout.of(compact).bar
	local tools = {}
	for index, tool in TOOLS do
		local function isOn(): boolean
			local mode = BuildBar.mode()
			return mode ~= nil and mode.action == tool.action
		end
		table.insert(
			tools,
			IconButton({
				Name = tool.action,
				icon = function()
					return if tool.action == "Rotate" and Store.buildTarget() then "copy" else tool.icon
				end,
				size = look.tool,
				label = function()
					local target = Store.buildTarget()
					local special = if target then targetLabel(tool.action, target) else nil
					return special or (if compact then "" else tool.label)
				end,
				labelSize = layout.label,
				LayoutOrder = index,
				modifier = {
					Anchors.set(if tool.action == "ToggleBuild" then "done" else `tool_{tool.action}`),
					-- The tool that is on stands out from the rest.
					New("UIScale")({
						Motion.animate({
							Scale = function()
								return if isOn() then 1.14 else 1
							end,
						}, Theme.motion.release),
					}),
				},
				-- Plain until it is on, so that the one that is on is the only one in colour. Done is always green.
				fill = function()
					if tool.action == "ToggleBuild" or isOn() then
						return tool.fill
					end
					return Theme.fills.panel
				end,
				strokeColor = function()
					return if isOn() then Theme.colors.white else Theme.colors.ink
				end,
				breathe = isOn,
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
	return tools
end

-- The tools in a grid, for a phone, where they go in the menu's place.
function BuildBar.Tools(props: Props): any
	local look = HudLayout.of(props.compact).bar
	return New("Frame")(Props.forward(props, {
		Name = "BuildTools",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(
			look.tool * HudLayout.TOOL_COLUMNS + look.toolGap * (HudLayout.TOOL_COLUMNS - 1),
			look.tool * 2 + look.toolGap
		),
		New("UIGridLayout")({
			CellSize = UDim2.fromOffset(look.tool, look.tool),
			CellPadding = UDim2.fromOffset(look.toolGap, look.toolGap),
			FillDirectionMaxCells = HudLayout.TOOL_COLUMNS,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		toolButtons(props.compact),
	}))
end

function BuildBar.View(props: Props): any
	local compact = props.compact
	local layout = if compact then COMPACT else REGULAR
	local look = HudLayout.of(compact).bar

	local function moreSlot(): any
		return Pressable({
			Name = `Slot{SLOTS}`,
			Size = UDim2.fromOffset(look.slot, look.slotHeight),
			LayoutOrder = SLOTS,
			radius = look.slot * 0.2,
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
			Size = UDim2.fromOffset(look.slot, look.slotHeight),
			LayoutOrder = index,
			radius = look.slot * 0.2,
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

	local slots = {}
	for index = 1, SLOTS - 1 do
		table.insert(slots, hotbarSlot(index))
	end
	table.insert(slots, moreSlot())

	local function row(name: string, height: number, gap: number, rowProps: { [any]: any }): any
		return New("Frame")(Props.forward(rowProps, {
			Name = name,
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, height),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Bottom,
				Padding = UDim.new(0, gap),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Props.children(rowProps),
		}))
	end

	local function fill(): Theme.Fill
		local mode = BuildBar.mode()
		return if mode then mode.fill else Theme.fills.panelDeep
	end

	local height = look.tip + look.tipGap + look.slotHeight
	return New("Frame")(Props.forward(props, {
		Name = "BuildBar",
		BackgroundTransparency = 1,
		Size = function()
			return UDim2.fromOffset(HudLayout.barWidth(compact, Store.inputMode() == "touch"), height)
		end,

		-- What's selected. In a tool's colour while the tool is on. It sits over the tools, or over the last slots on a
		-- phone, where the tools are elsewhere: the guide's arrow bounces over the first slots, and would cover it.
		New("Frame")({
			Name = "Status",
			AnchorPoint = Vector2.new(if compact then 1 else 0, 0),
			Position = UDim2.fromScale(if compact then 1 else 0, 0),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, look.tip),
			BackgroundColor3 = Theme.colors.white,
			Shape.corner(Theme.radius.round),
			Shape.fill(fill),
			Shape.outline(Theme.stroke.thin, function()
				return if BuildBar.mode() then Theme.colors.white else Theme.colors.ink
			end),
			New("UIScale")({ Motion.popWhen(Store.buildTool, 1.15) }),
			New("UIPadding")({
				PaddingLeft = UDim.new(0, look.tip * 0.3),
				PaddingRight = UDim.new(0, look.tip * 0.5),
			}),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, math.max(look.tip * 0.2, 6)),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Icon({
				name = function()
					local mode = BuildBar.mode()
					return if mode then mode.icon else "hammer"
				end,
				size = look.tip * 0.8,
				LayoutOrder = 1,
			}),
			Label({
				Text = status,
				size = layout.status,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
			}),
			-- The way out of a tool, the same for every tool and every input.
			Pressable({
				Name = "Stop",
				LayoutOrder = 3,
				Size = UDim2.fromOffset(look.stop.width, look.stop.height),
				radius = look.stop.height / 2,
				lip = 2,
				fill = Theme.fills.panelDeep,
				strokeColor = Theme.colors.white,
				Visible = function()
					return BuildBar.mode() ~= nil or Store.buildCarry() ~= nil
				end,
				onActivated = function()
					Input.press("Cancel")
				end,
				modifier = Anchors.set("tool_stop"),
				New("UIPadding")({
					PaddingLeft = UDim.new(0, look.tip * 0.3),
					PaddingRight = UDim.new(0, look.tip * 0.3),
				}),
				New("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 4),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Icon({ name = "cross", size = look.stop.height * 0.45, LayoutOrder = 1 }),
				Label({
					Text = Strings.build.stop,
					size = layout.status - 2,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromScale(0, 1),
					LayoutOrder = 2,
				}),
				KeyHint({ action = "Cancel", size = layout.key - 4, LayoutOrder = 3 }),
			}),
		}),

		New("Frame")({
			Name = "Row",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(0, look.tip + look.tipGap),
			Size = UDim2.new(1, 0, 0, look.slotHeight),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Bottom,
				Padding = UDim.new(0, look.split),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			if compact then nil else row("Tools", look.tool, look.toolGap, { LayoutOrder = 1, toolButtons(compact) }),
			row("Slots", look.slotHeight, look.slotGap, { LayoutOrder = 2, slots }),
		}),
	}))
end

return BuildBar
