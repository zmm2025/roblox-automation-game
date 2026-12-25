--!strict
--# selene: allow(mixed_table)
-- What goes over the screen for the finale: a button to skip it once it can be, the title when the star lights, and
-- afterwards a card with the Sparks it gave counting up and the way to Recore again. The card never takes the screen:
-- everything else still works while it's up, and it goes by itself.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Button = require("../components/Button")
local Icon = require("../components/Icon")
local KeyHint = require("../components/KeyHint")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Panel = require("../components/Panel")
local Recore = require(ReplicatedStorage.Shared.rules.Recore)
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

local SLAM = TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local LEAVE = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
-- How long the Sparks take to count up.
local COUNT_SECONDS = 1.2
-- The reward card's star, the room beside it, and how tall it and its two lines are.
local STAR = 72
local STAR_GAP = 12
local HEAD = 78

local function skipButton(): any
	local function present(): boolean
		local finale = Store.finale()
		return finale ~= nil and finale.canSkip
	end
	return New("Frame")({
		Name = "Skip",
		AnchorPoint = Vector2.new(1, 1),
		-- Over the bottom bar, in from the corner.
		Position = UDim2.new(1, -24, 0.94, -12),
		Size = UDim2.fromOffset(150, 54),
		BackgroundTransparency = 1,
		Visible = Motion.linger(present, LEAVE.Time),
		New("UIScale")({
			Motion.animate({
				Scale = function()
					return if not present() then 0 elseif Viewport.compact() then 0.8 else 1
				end,
			}, function()
				return if present() then Theme.motion.panelIn else Theme.motion.panelOut
			end),
		}),
		Button({
			label = Strings.finale.skip,
			kind = "secondary",
			textSize = 24,
			Size = UDim2.fromScale(1, 1),
			onActivated = Store.skipFinale,
			KeyHint({ action = "Skip", size = 22, still = true, LayoutOrder = 2 }),
		}),
	})
end

-- Under the star, which FinaleShots keeps in the upper half of the picture, and over the bottom bar. The Skip button is in
-- the corner beside the second line.
local function litTitle(): any
	local function present(): boolean
		local finale = Store.finale()
		return finale ~= nil and finale.lit
	end
	local tier = Vide.derive(function()
		local finale = Store.finale()
		return if finale then finale.tier else 1
	end)
	return New("Frame")({
		Name = "Lit",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.71),
		Size = UDim2.fromScale(1, 0.34),
		BackgroundTransparency = 1,
		Visible = Motion.linger(present, LEAVE.Time),
		New("UIScale")({
			Motion.animate({
				Scale = function()
					return if present() then 1 else 2.2
				end,
			}, function()
				return if present() then SLAM else LEAVE
			end),
		}),
		Label({
			Name = "Title",
			Text = function()
				return if tier() > 1 then Strings.finale.grewTitle else Strings.finale.litTitle
			end,
			size = 96,
			fit = true,
			stroke = 6,
			gradient = Theme.fills.gold,
			AnchorPoint = Vector2.new(0.5, 0.5),
			-- offset: its slot in the stack of three down the screen, not a centring.
			Position = UDim2.fromScale(0.5, 0.42),
			Size = UDim2.fromScale(0.86, 0.56),
		}),
		Label({
			Name = "Level",
			Text = function()
				return Text.fill(Strings.finale.litLevel, { level = tier() })
			end,
			size = 32,
			fit = true,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.76),
			Size = UDim2.fromScale(0.5, 0.2),
		}),
	})
end

local function rewardCard(): any
	-- The last one, which stays while the card leaves.
	local shown = Vide.source(nil :: Store.FinaleReward?)
	local counted = Vide.source(0)
	Vide.effect(function()
		local reward = Store.finaleReward()
		if reward == nil then
			return
		end
		shown(reward)
		counted(0)
		local startedAt = os.clock()
		local counting: RBXScriptConnection? = nil
		counting = RunService.PreRender:Connect(function()
			local t = math.min((os.clock() - startedAt) / COUNT_SECONDS, 1)
			counted(math.round(reward.sparks * (1 - (1 - t) ^ 3)))
			if t >= 1 and counting then
				counting:Disconnect()
			end
		end)
		Vide.cleanup(function()
			if counting then
				counting:Disconnect()
			end
		end)
	end)
	local function present(): boolean
		return Store.finaleReward() ~= nil and Store.cinematic() == nil
	end
	local function sparks(): number
		local reward = shown()
		return if reward then reward.sparks else 0
	end
	-- At the bottom, below the toasts; unlocks wait for it to go (see Store).
	return Panel({
		Name = "FinaleReward",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -24),
		Size = UDim2.fromOffset(460, 212),
		fill = Theme.fills.panel,
		padding = 14,
		Visible = Motion.linger(present, Theme.motion.panelOut.Time),
		modifier = New("UIScale")({
			Motion.animate({
				Scale = function()
					return if not present() then 0 elseif Viewport.compact() then 0.62 else 1
				end,
			}, function()
				return if present() then Theme.motion.panelIn else Theme.motion.panelOut
			end),
		}),
		-- The star, centred by layout beside its two lines: the title, and the Sparks it gave.
		New("Frame")({
			Name = "Head",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, HEAD),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, STAR_GAP),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Icon({ name = "star_beacon", size = STAR, LayoutOrder = 1 }),
			New("Frame")({
				Name = "Lines",
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -STAR - STAR_GAP, 1, 0),
				LayoutOrder = 2,
				New("UIListLayout")({
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 2),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Label({
					Name = "Title",
					LayoutOrder = 1,
					Text = function()
						local reward = shown()
						return Text.fill(Strings.finale.rewardTitle, { level = if reward then reward.tier else 1 })
					end,
					size = 30,
					fit = true,
					color = Theme.colors.gold,
					TextXAlignment = Enum.TextXAlignment.Left,
					Size = UDim2.new(1, 0, 0, 36),
				}),
				New("Frame")({
					Name = "Sparks",
					LayoutOrder = 2,
					Size = UDim2.new(1, 0, 0, 40),
					BackgroundTransparency = 1,
					Visible = function()
						return sparks() > 0
					end,
					New("UIListLayout")({
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 6),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					Icon({ name = "sparks", size = 34, LayoutOrder = 1 }),
					Label({
						Name = "Count",
						Text = function()
							return Text.fill(Strings.finale.rewardSparks, { count = counted() })
						end,
						size = 34,
						color = Theme.colors.mint,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						LayoutOrder = 2,
					}),
				}),
			}),
		}),
		Label({
			Name = "Offer",
			Text = function()
				local reward = shown()
				if reward == nil or Recore.raisesBeacon(reward.tier) then
					return Strings.finale.recoreOffer
				end
				-- As tall as it goes.
				local pays = Recore.gainOf(Store.lifetime(), Store.shards()) > 0
				return if pays then Strings.orders.recoreShards else ""
			end,
			size = 20,
			font = "bodyHeavy",
			fit = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(0, 84),
			Size = UDim2.new(1, 0, 0, 26),
		}),
		Button({
			label = Strings.finale.recoreAgain,
			icon = "recore",
			kind = "primary",
			textSize = 24,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(0.62, -6, 0, 60),
			onActivated = function()
				Store.dismissFinaleReward()
				Store.openScreen("recore")
			end,
		}),
		Button({
			label = Strings.finale.later,
			kind = "secondary",
			textSize = 22,
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.fromScale(1, 1),
			Size = UDim2.new(0.38, -6, 0, 60),
			onActivated = Store.dismissFinaleReward,
		}),
	})
end

return function(): any
	return New("Frame")({
		Name = "Finale",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		skipButton(),
		litTitle(),
		rewardCard(),
	})
end
