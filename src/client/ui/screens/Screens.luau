--!strict
--# selene: allow(mixed_table)
-- The screens that open over the game. The ones without a view are empty windows for now.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildMenu = require("./BuildMenu")
local Button = require("../components/Button")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Modal = require("../components/Modal")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

type Screen = {
	title: string,
	icon: string,
	fill: Theme.Fill,
	-- What is in it.
	view: (() -> any)?,
	-- Or a line of placeholder text.
	body: (() -> string)?,
	-- Buttons to other screens.
	links: { Store.Screen }?,
}

local SCREENS: { [Store.Screen]: Screen } = {
	shop = {
		title = Strings.shop.title,
		icon = "shop",
		fill = Theme.fills.gold,
		body = function()
			return NumberFormat.cash(Store.cash())
		end,
	},
	codex = {
		title = Strings.codex.title,
		icon = "codex",
		fill = Theme.fills.purple,
		body = function()
			local codex = Store.codex()
			return Text.fill(Strings.codex.progress, { count = codex.found, target = codex.total })
		end,
	},
	recore = {
		title = Strings.recore.title,
		icon = "recore",
		fill = Theme.fills.pink,
		body = function()
			return if Store.unlocks().recore then Strings.recore.shardBonus else Strings.recore.locked
		end,
	},
	settings = {
		title = Strings.hud.settings,
		icon = "gear",
		fill = Theme.fills.blue,
		body = function()
			return `{Strings.settings.music}, {Strings.settings.effects}, {Strings.settings.machines}`
		end,
	},
	recipes = {
		title = Strings.recipes.title,
		icon = "book",
		fill = Theme.fills.green,
		body = function()
			return Strings.recipes.tapHint
		end,
	},
	build = {
		title = Strings.build.menu.title,
		icon = "hammer",
		fill = Theme.fills.orange,
		view = BuildMenu,
	},
	more = {
		title = Strings.hud.more,
		icon = "more",
		fill = Theme.fills.blue,
		links = { "recipes", "settings" },
	},
}

local function body(screen: Screen): any
	local compact = Vide.untrack(Viewport.compact)
	local contents: { any } = {}
	if screen.body then
		table.insert(contents, Icon({ name = screen.icon, size = if compact then 84 else 150, LayoutOrder = 1 }))
		table.insert(
			contents,
			Label({
				Text = screen.body,
				size = if compact then 24 else 34,
				Size = UDim2.new(0.9, 0, 0, if compact then 30 else 44),
				LayoutOrder = 2,
			})
		)
	end
	local links: { any } = screen.links or {}
	for index, link in links do
		local target = SCREENS[link]
		table.insert(
			contents,
			Button({
				label = target.title,
				icon = target.icon,
				kind = if index == 1 then "primary" else "secondary",
				textSize = if compact then 22 else 30,
				Size = UDim2.fromOffset(if compact then 260 else 360, if compact then 60 else 84),
				LayoutOrder = index,
				onActivated = function()
					Store.openScreen(link)
				end,
			})
		)
	end
	return New("Frame")({
		Name = "Contents",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		New("UIListLayout")({
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, if compact then 12 else 24),
		}),
		contents,
	})
end

return function(): any
	local windows: { [any]: any } = {}
	for name, screen in SCREENS do
		windows[name] = function(present: any): (any, number)
			local window = Modal.View({
				title = screen.title,
				icon = screen.icon,
				fill = screen.fill,
				present = present,
				onClose = Store.closeScreen,
				if screen.view then screen.view() else body(screen),
			})
			return window, Modal.CLOSE_SECONDS
		end
	end
	return Vide.switch(Store.screen :: any)(windows)
end
