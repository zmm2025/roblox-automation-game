--!strict
--# selene: allow(mixed_table)
-- The screens that open over the game. Settings opens from the gear (or P), not from the rail.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildMenu = require("./BuildMenu")
local CodexScreen = require("./CodexScreen")
local Modal = require("../components/Modal")
local QuestList = require("./QuestList")
local RecoreScreen = require("./RecoreScreen")
local SettingsScreen = require("./SettingsScreen")
local Shop = require("./Shop")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)

type Screen = {
	title: string,
	icon: string,
	fill: Theme.Fill,
	-- What is in it.
	view: () -> any,
	-- A bigger window.
	wide: boolean?,
	-- One a little bigger on a phone.
	tall: boolean?,
}

local SCREENS: { [Store.Screen]: Screen } = {
	shop = {
		title = Strings.shop.title,
		icon = "shop",
		fill = Theme.fills.gold,
		view = Shop,
	},
	codex = {
		title = Strings.codex.title,
		icon = "codex",
		fill = Theme.fills.purple,
		view = CodexScreen,
		wide = true,
	},
	recore = {
		title = Strings.recore.title,
		icon = "recore",
		fill = Theme.fills.pink,
		view = RecoreScreen,
		tall = true,
	},
	settings = {
		title = Strings.hud.settings,
		icon = "gear",
		fill = Theme.fills.blue,
		view = SettingsScreen,
	},
	quests = {
		title = Strings.questList.title,
		icon = "list",
		fill = Theme.fills.gold,
		view = QuestList,
	},
	build = {
		title = Strings.build.menu.title,
		icon = "hammer",
		fill = Theme.fills.orange,
		view = BuildMenu,
	},
}

return function(): any
	local windows: { [any]: any } = {}
	for name, screen in SCREENS do
		windows[name] = function(present: any): (any, number)
			local window = Modal.View({
				title = screen.title,
				icon = screen.icon,
				fill = screen.fill,
				present = present,
				wide = screen.wide,
				tall = screen.tall,
				onClose = Store.closeScreen,
				screen.view(),
			})
			return window, Modal.CLOSE_SECONDS
		end
	end
	return Vide.switch(Store.screen :: any)(windows)
end
