--!strict
--# selene: allow(mixed_table)
-- Build mode's bar: the building slots in one row in the middle of the screen, and over them one line saying what's
-- selected. The tools are apart from it (BuildBar.Tools), in the bottom-right corner, or by touch and on a phone in the
-- menu's place, so they never push the slots aside. Nothing on it grows, shrinks or pulses, and a building keeps its
-- slot for good (see build/Quote.pins). A tool that is on is unmistakable: its button fills with the tool's colour while
-- the others stay plain, the line over the slots takes the same colour and names the tool, and with a mouse a small tag
-- in that colour follows the pointer (see BuildCursor). Every tool goes on and off the same way: its button or key turns
-- it on, and the same again, right-click, Esc, picking a building or B turns it off (see build/ToolKeys). HudLayout
-- says how big it all is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require("../../input/Actions")
local Anchors = require("../Anchors")
local HudLayout = require("../HudLayout")
local Icon = require("../components/Icon")
local IconButton = require("../components/IconButton")
local Input = require("../../input/Input")
local KeyHint = require("../components/KeyHint")
local Label = require("../components/Label")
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

-- In the grid's order, four across in the corner and three in the menu's place: the tools that stay on over the ones that act at once, with Done in the corner.
local TOOLS: { ToolButton } = {
	{ action = "Move", icon = "move", label = Strings.build.move, fill = Theme.fills.blue, tool = "move" },
	{ action = "Upgrade", icon = "upgrade", label = Strings.build.upgrade, fill = Theme.fills.pink, tool = "upgrade" },
	{ action = "Remove", icon = "trash", label = Strings.build.remove, fill = Theme.fills.red, tool = "remove" },
	{ action = "Clear", icon = "broom", label = Strings.build.clear, fill = Theme.fills.blue, tool = "clear" },
	{ action = "Rotate", icon = "rotate", label = Strings.build.rotate, fill = Theme.fills.blue },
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

-- What the line over the slots says: nothing while nothing is selected.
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
	return ""
end

-- What a tool's button says when a building has been picked.
local function targetLabel(action: string, target: Store.BuildTarget): string?
	if action == "Upgrade" then
		if target.upgrade then
			return NumberFormat.cash(target.upgrade)
		end
		return if Upgrades.isLane(target.typeId) then nil else Strings.build.offer.top
	elseif action == "Remove" and target.refund > 0 then
		return Text.fill(Strings.hud.salePopup, { cash = NumberFormat.cash(target.refund) })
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
		-- Each button has a cell of its own that is always there, so that one that hides moves none of the others.
		table.insert(
			tools,
			New("Frame")({
				Name = tool.action,
				BackgroundTransparency = 1,
				LayoutOrder = index,
				IconButton({
					Name = "Button",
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
					still = true,
					modifier = Anchors.set(if tool.action == "ToggleBuild" then "done" else `tool_{tool.action}`),
					-- Plain until it is on, so that the one that is on is the only one in colour. Done is always green.
					fill = function()
						if tool.action == "ToggleBuild" or isOn() then
							return tool.fill
						end
						return Theme.fills.panel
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
						-- Over the button's corner, in the room over its row, clear of its icon.
						AnchorPoint = Vector2.new(0, 1),
						Position = UDim2.fromOffset(-6, 6),
						ZIndex = 6,
						Visible = function()
							return tool.action ~= "Rotate" or Store.buildTarget() == nil
						end,
					}),
					if tool.action == "Rotate"
						then KeyHint({
							action = "Copy",
							size = layout.key - 2,
							AnchorPoint = Vector2.new(0, 1),
							Position = UDim2.fromOffset(-6, 6),
							ZIndex = 6,
							Visible = function()
								return Store.buildTarget() ~= nil
							end,
						})
						else nil,
				}),
			})
		)
	end
	return tools
end

-- The tools in a grid: four across in the bottom-right corner, or three across by touch and on a phone in the menu's
-- place.
function BuildBar.Tools(props: Props): any
	local look = HudLayout.of(props.compact).bar
	return New("Frame")(Props.forward(props, {
		Name = "BuildTools",
		BackgroundTransparency = 1,
		Size = function()
			local width, height = HudLayout.toolsSize(props.compact, Store.inputMode() == "touch")
			return UDim2.fromOffset(width, height)
		end,
		-- Room over each row for the keycaps on the buttons' corners.
		New("UIPadding")({ PaddingTop = UDim.new(0, look.keyRoom) }),
		New("UIGridLayout")({
			CellSize = UDim2.fromOffset(look.tool, look.tool),
			CellPadding = UDim2.fromOffset(look.toolGap, look.keyRoom),
			FillDirectionMaxCells = function()
				return HudLayout.toolColumns(props.compact, Store.inputMode() == "touch")
			end,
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
			still = true,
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
				-- offset: centred in the room above the caption along the bottom, like the other slots' icons.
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
			-- A gamepad's Select puts its selection here, and A opens it.
			KeyHint({
				action = "OpenMenu",
				size = layout.key,
				gamepadOnly = true,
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
			still = true,
			-- The one picked is filled gold: no outline, and nothing grows.
			fill = function()
				if locked() then
					return Theme.fills.disabled
				end
				return if selected() then Theme.fills.gold else Theme.fills.panel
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

	local function fill(): Theme.Fill
		local mode = BuildBar.mode()
		return if mode then mode.fill else Theme.fills.panelDeep
	end

	local height = look.tip + look.tipGap + look.slotHeight
	return New("Frame")(Props.forward(props, {
		Name = "BuildBar",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(HudLayout.barWidth(compact), height),

		-- What's selected, in the middle over the slots, and only while something is. In a tool's colour while the tool
		-- is on.
		New("Frame")({
			Name = "Status",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, look.tip),
			BackgroundColor3 = Theme.colors.white,
			Visible = function()
				return status() ~= ""
			end,
			Shape.corner(Theme.radius.round),
			Shape.fill(fill),
			Shape.outline(Theme.stroke.thin),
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
		}),

		New("Frame")({
			Name = "Slots",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(0, look.tip + look.tipGap),
			Size = UDim2.new(1, 0, 0, look.slotHeight),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Bottom,
				Padding = UDim.new(0, look.slotGap),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			slots,
		}),
		-- L1 and R1 step through the slots on a gamepad: their buttons at either end, where the number keys show on a
		-- keyboard.
		KeyHint({
			action = "PreviousSlot",
			size = layout.key,
			gamepadOnly = true,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(0, -6, 1, -look.slotHeight / 2),
		}),
		KeyHint({
			action = "NextSlot",
			size = layout.key,
			gamepadOnly = true,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(1, 6, 1, -look.slotHeight / 2),
		}),
	}))
end

return BuildBar
