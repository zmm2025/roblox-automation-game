--!strict
--# selene: allow(mixed_table)
-- The menu buttons on the left edge. A column, or two by two on phones so the thumbstick has room.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Anchors = require("../Anchors")
local IconButton = require("../components/IconButton")
local New = require("../New")
local Props = require("../Props")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../Theme")

export type Props = {
	compact: boolean,
	[any]: any,
}

local BUTTONS: { { screen: Store.Screen, icon: string, label: string, fill: Theme.Fill } } = {
	{ screen = "shop", icon = "shop", label = Strings.hud.shop, fill = Theme.fills.gold },
	{ screen = "codex", icon = "codex", label = Strings.hud.codex, fill = Theme.fills.purple },
	{ screen = "recore", icon = "recore", label = Strings.hud.recore, fill = Theme.fills.pink },
	{ screen = "more", icon = "more", label = Strings.hud.more, fill = Theme.fills.blue },
}

return function(props: Props): any
	local compact = props.compact
	local size = if compact then 50 else 78
	local gap = if compact then 8 else 14

	local buttons = {}
	for index, button in BUTTONS do
		table.insert(
			buttons,
			IconButton({
				Name = button.screen,
				icon = button.icon,
				size = size,
				label = button.label,
				labelSize = if compact then 14 else 20,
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
			})
		)
	end

	return New("Frame")(Props.forward(props, {
		Name = "Rail",
		BackgroundTransparency = 1,
		Size = if compact
			then UDim2.fromOffset(size * 2 + gap, size * 2 + gap)
			else UDim2.fromOffset(size, size * #BUTTONS + gap * (#BUTTONS - 1)),
		New("UIGridLayout")({
			CellSize = UDim2.fromOffset(size, size),
			CellPadding = UDim2.fromOffset(gap, gap),
		}),
		buttons,
		Props.children(props),
	}))
end
