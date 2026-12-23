--!strict
--# selene: allow(mixed_table)
-- The menu buttons on the left edge, under the cash and the bag. A column, or one row on phones so the thumbstick has
-- room under it. HudLayout says how big they are.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Anchors = require("../Anchors")
local HudLayout = require("../HudLayout")
local IconButton = require("../components/IconButton")
local KeyHint = require("../components/KeyHint")
local New = require("../New")
local Props = require("../Props")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../Theme")

export type Props = {
	compact: boolean,
	[any]: any,
}

-- `action` is the key that opens it, shown on its corner as the Build button's is.
local BUTTONS: { { screen: Store.Screen, icon: string, label: string, fill: Theme.Fill, action: string? } } = {
	{ screen = "shop", icon = "shop", label = Strings.hud.shop, fill = Theme.fills.gold, action = "OpenShop" },
	{ screen = "codex", icon = "codex", label = Strings.hud.codex, fill = Theme.fills.purple, action = "OpenCodex" },
	{ screen = "recore", icon = "recore", label = Strings.hud.recore, fill = Theme.fills.pink, action = nil },
}

local Rail = {}

-- How many buttons it has, for HudLayout.
Rail.COUNT = #BUTTONS

function Rail.View(props: Props): any
	local compact = props.compact
	local look = HudLayout.of(compact).rail
	local size, gap = look.size, look.gap

	local buttons = {}
	for index, button in BUTTONS do
		table.insert(
			buttons,
			IconButton({
				Name = button.screen,
				icon = button.icon,
				size = size,
				label = button.label,
				labelSize = if compact then 14 else 18,
				fill = button.fill,
				LayoutOrder = index,
				-- The Codex counts what there is to claim, as the server tells it.
				dot = function()
					if button.screen == "codex" then
						return Store.unclaimed() > 0
					end
					return Store.dots()[button.screen] == true
				end,
				count = if button.screen == "codex" then Store.unclaimed else nil,
				onActivated = function()
					Store.toggleScreen(button.screen)
				end,
				modifier = if index == 1 then Anchors.set("menu") else nil,
				if button.action
					then KeyHint({
						action = button.action,
						size = if compact then 18 else 24,
						Position = UDim2.fromOffset(-7, -7),
						ZIndex = 6,
					})
					else nil,
				-- A gamepad's Select puts its selection on the menu, here first.
				if index == 1
					then KeyHint({
						action = "OpenMenu",
						size = if compact then 18 else 24,
						gamepadOnly = true,
						Position = UDim2.fromOffset(-7, -7),
						ZIndex = 6,
					})
					else nil,
			})
		)
	end

	return New("Frame")(Props.forward(props, {
		Name = "Rail",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(
			size * look.columns + gap * (look.columns - 1),
			size * math.ceil(#BUTTONS / look.columns) + gap * (math.ceil(#BUTTONS / look.columns) - 1)
		),
		New("UIGridLayout")({
			CellSize = UDim2.fromOffset(size, size),
			CellPadding = UDim2.fromOffset(gap, gap),
			FillDirectionMaxCells = look.columns,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		buttons,
		Props.children(props),
	}))
end

return Rail
