--!strict
--# selene: allow(mixed_table)
-- Starts the UI.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Banner = require("./hud/Banner")
local BreakthroughView = require("./hud/BreakthroughView")
local CoinBurst = require("./hud/CoinBurst")
local DevPanel = require("./dev/DevPanel")
local DiscoveryCard = require("./hud/DiscoveryCard")
local FinaleView = require("./hud/FinaleView")
local GuideView = require("./hud/GuideView")
local Hud = require("./hud/Hud")
local Input = require("../input/Input")
local JumpButton = require("./JumpButton")
local LoadingNote = require("./hud/LoadingNote")
local MomentCard = require("./hud/MomentCard")
local Notices = require("./hud/Notices")
local RevealView = require("./hud/RevealView")
local ScalingRoot = require("./components/ScalingRoot")
local Store = require("../state/Store")
local Screens = require("./screens/Screens")
local Theme = require("./Theme")
local Ticker = require("./hud/Ticker")
local Tooltip = require("./components/Tooltip")
local TouchArea = require("./components/TouchArea")
local VaultScreen = require("./screens/VaultScreen")
local Vide = require(ReplicatedStorage.Packages.Vide)
local configureCoreGui = require("./CoreGui")

local App = {}

function App.start()
	configureCoreGui()
	Vide.mount(function()
		Input.start()
		TouchArea.start()
		local hud = ScalingRoot({ name = "Hud", zIndex = Theme.zIndex.hud, measure = true, Hud(), CoinBurst.Under() })
		JumpButton(hud)
		return {
			hud,
			ScalingRoot({
				name = "Screens",
				-- Recore's confirmation waits for an answer, so nothing may cover it.
				zIndex = function()
					return if Store.screen() == "recore" then Theme.zIndex.answer else Theme.zIndex.modal
				end,
				Screens(),
			}),
			-- The Vault's Claim, over every notice and card.
			ScalingRoot({ name = "Answers", zIndex = Theme.zIndex.answer, VaultScreen() }),
			ScalingRoot({
				name = "Overlay",
				zIndex = Theme.zIndex.overlay,
				LoadingNote(),
				BreakthroughView(),
				Ticker(),
				GuideView(),
				-- Over the guide's line, which it covers on a phone for the few seconds it is up.
				Banner(),
				-- Coins fly over the HUD and under every card at the bottom of the screen: those all come after them.
				CoinBurst.Over(),
				RevealView(),
				FinaleView(),
				MomentCard(),
				DiscoveryCard(),
				Notices(),
				Tooltip.View(),
			}),
		}
	end, Players.LocalPlayer:WaitForChild("PlayerGui"))
	-- Only in Studio.
	DevPanel.start()
end

return App
