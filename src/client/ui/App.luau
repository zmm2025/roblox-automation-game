--!strict
--# selene: allow(mixed_table)
-- Starts the UI.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BreakthroughView = require("./hud/BreakthroughView")
local CoinBurst = require("./hud/CoinBurst")
local GuideView = require("./hud/GuideView")
local Hud = require("./hud/Hud")
local Input = require("../input/Input")
local JumpButton = require("./JumpButton")
local MomentCard = require("./hud/MomentCard")
local ScalingRoot = require("./components/ScalingRoot")
local Screens = require("./screens/Screens")
local Theme = require("./Theme")
local ToastStack = require("./hud/ToastStack")
local Tooltip = require("./components/Tooltip")
local Vide = require(ReplicatedStorage.Packages.Vide)
local configureCoreGui = require("./CoreGui")

local App = {}

function App.start()
	configureCoreGui()
	Vide.mount(function()
		Input.start()
		local hud = ScalingRoot({ name = "Hud", zIndex = Theme.zIndex.hud, measure = true, Hud() })
		JumpButton(hud)
		return {
			hud,
			ScalingRoot({ name = "Screens", zIndex = Theme.zIndex.modal, Screens() }),
			ScalingRoot({
				name = "Overlay",
				zIndex = Theme.zIndex.overlay,
				BreakthroughView(),
				MomentCard(),
				GuideView(),
				CoinBurst(),
				ToastStack(),
				Tooltip.View(),
			}),
		}
	end, Players.LocalPlayer:WaitForChild("PlayerGui"))
end

return App
