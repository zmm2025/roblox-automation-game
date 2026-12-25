--!strict
--# selene: allow(mixed_table)
-- The menu buttons on the left edge, under the cash and the bag. A column, or one row on phones so the thumbstick has
-- room under it. HudLayout says how big they are.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Anchors = require("../Anchors")
local Focus = require("../../input/Focus")
local HudLayout = require("../HudLayout")
local IconButton = require("../components/IconButton")
local KeyHint = require("../components/KeyHint")
local New = require("../New")
local Props = require("../Props")
local Recore = require(ReplicatedStorage.Shared.rules.Recore)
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

-- Where a button's keycap goes: on its corner, and on a phone, where the buttons are in a row, clear of the badge of the
-- one before it.
local function capAt(compact: boolean): UDim2
	return UDim2.fromOffset(if compact then 9 else -7, -7)
end

local Rail = {}

-- Whether a button shows. Recore stays out of sight until the game has offered one (see Recore.isOffered). Read inside a
-- Vide effect or property.
local function shows(screen: Store.Screen): boolean
	if screen ~= "recore" then
		return true
	end
	local state = Store.recore()
	return Recore.isOffered(state.ready, state.count)
end

-- How many buttons it has now, for HudLayout. Read inside a Vide effect or property.
function Rail.count(): number
	local count = 0
	for _, button in BUTTONS do
		if shows(button.screen) then
			count += 1
		end
	end
	return count
end

function Rail.View(props: Props): any
	local compact = props.compact
	local look = HudLayout.of(compact).rail
	local width, size, gap = look.width, look.size, look.gap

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
				-- A badge stands over its button's top right corner. In a phone's row it reaches the next button, so each is
				-- drawn over the ones after it; in a column it reaches the one above, so each is drawn over the ones before it.
				ZIndex = if compact then #BUTTONS - index + 1 else index,
				Visible = function()
					return shows(button.screen)
				end,
				-- The Codex counts what there is to claim, as the server tells it.
				dot = function()
					if button.screen == "codex" then
						return Store.unclaimed() > 0
					end
					return Store.dots()[button.screen] == true
				end,
				count = if button.screen == "codex" then Store.unclaimed else nil,
				dotAt = UDim2.new(1, -4, 0, look.dot),
				onActivated = function()
					Store.toggleScreen(button.screen)
				end,
				modifier = if index == 1 then Anchors.set("menu") else nil,
				if button.action
					then KeyHint({
						action = button.action,
						size = if compact then 18 else 24,
						Position = capAt(compact),
						ZIndex = 6,
					})
					else nil,
				-- A gamepad's Select puts its selection on the menu, here first, unless the guide points elsewhere.
				if index == 1
					then KeyHint({
						action = function()
							return if Focus.startsAt("menu") then "OpenMenu" else nil
						end,
						size = if compact then 18 else 24,
						gamepadOnly = true,
						Position = capAt(compact),
						ZIndex = 6,
					})
					else nil,
			})
		)
	end

	return New("Frame")(Props.forward(props, {
		Name = "Rail",
		BackgroundTransparency = 1,
		Size = function()
			local columns = math.min(look.columns, Rail.count())
			local rows = math.ceil(Rail.count() / look.columns)
			return UDim2.fromOffset(width * columns + gap * (columns - 1), size * rows + gap * (rows - 1))
		end,
		New("UIGridLayout")({
			CellSize = UDim2.fromOffset(width, size),
			CellPadding = UDim2.fromOffset(gap, gap),
			FillDirectionMaxCells = look.columns,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		buttons,
		Props.children(props),
	}))
end

return Rail
