--!strict
--# selene: allow(mixed_table)
-- The Offline Vault, for a player who has been away: its door rolls away and the cash inside counts up. Collecting it
-- throws the coins at their cash. Clicking anywhere skips to the end.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Comfort = require("../../state/Comfort")
local Button = require("../components/Button")
local Cues = require("../../play/Cues")
local Heap = require("../components/Heap")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local Net = require(ReplicatedStorage.Net)
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local ProgressBar = require("../components/ProgressBar")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Tracks = require(ReplicatedStorage.Shared.content.Upgrades)
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

-- When each thing happens, in seconds from the start.
local UNLOCK = 0.45
local OPEN = 0.95
local COUNT = 1.35
local FULL = 3.1
local CLOSE_SECONDS = 0.25

local SPIN = TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.InOut)
local ROLL = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local BURST = TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local RAYS = 12
local SPIN_DEGREES = 18 -- a second
-- Bursts of coins when it's collected.
local BURSTS = 5
local COINS = 12

-- Where things go, from the middle of the screen.
local REGULAR = {
	vault = { x = 0, y = -126, size = 250 },
	rays = 1180,
	title = { x = 0, y = -294, size = 60 },
	earned = { x = 0, y = 24, size = 28 },
	cash = { x = 0, y = 78, size = 92 },
	away = { x = 0, y = 131, size = 26 },
	bar = { x = 0, y = 168, width = 380, height = 30, size = 20 },
	claim = { x = 0, y = 247, width = 330, height = 88, size = 44 },
	hint = { x = 0, y = 316, size = 22 },
	-- How far it reaches up or down from the middle, the title's words and the hint's included.
	reach = 334,
}
local COMPACT = {
	vault = { x = -205, y = 8, size = 180 },
	rays = 700,
	title = { x = 110, y = -122, size = 38 },
	earned = { x = 110, y = -82, size = 20 },
	cash = { x = 110, y = -46, size = 58 },
	away = { x = 110, y = -8, size = 20 },
	bar = { x = 110, y = 20, width = 300, height = 24, size = 16 },
	claim = { x = 110, y = 78, width = 260, height = 62, size = 34 },
	hint = { x = 110, y = 130, size = 16 },
	reach = 148,
}

-- The room it keeps from the top and bottom edges, in design pixels, when it is scaled down to fit a short window.
local EDGE = 10

-- Where the coins in the vault are, as shares of its size.
local PILE = {
	{ x = 0.3, y = 0.66, size = 0.3 },
	{ x = 0.7, y = 0.66, size = 0.3 },
	{ x = 0.5, y = 0.7, size = 0.34 },
	{ x = 0.38, y = 0.46, size = 0.3 },
	{ x = 0.63, y = 0.47, size = 0.3 },
	{ x = 0.5, y = 0.3, size = 0.28 },
}

local function at(place: { x: number, y: number }): UDim2
	return UDim2.new(0.5, place.x, 0.5, place.y)
end

-- A circle, as a share of what it's in.
local function disc(share: number, fill: Theme.Fill, props: { any }): any
	return New("Frame")({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(share, share),
		BackgroundColor3 = Theme.colors.white,
		Shape.corner(Theme.radius.round),
		Shape.fill(fill),
		Shape.outline(Theme.stroke.thick),
		props,
	})
end

-- How thick the wheel's rim is.
local RIM = 12

local function rimStroke(color: Color3, thickness: number): any
	return New("UIStroke")({
		Color = color,
		Thickness = thickness,
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
	})
end

-- The wheel on the door: three bars across a rim.
local function handle(): any
	local spokes: { any } = {}
	for index = 1, 3 do
		table.insert(
			spokes,
			New("Frame")({
				Name = "Spoke",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(1.24, 0.13),
				Rotation = index * 60,
				BackgroundColor3 = Theme.colors.gold,
				Shape.corner(Theme.radius.round),
				Shape.outline(Theme.stroke.medium),
			})
		)
	end
	return New("Frame")({
		Name = "Handle",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.56, 0.56),
		BackgroundTransparency = 1,
		ZIndex = 3,
		spokes,
		-- Over the bars, whose ends are its grips.
		New("Frame")({
			Name = "Rim",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.86, 0.86),
			BackgroundTransparency = 1,
			ZIndex = 2,
			Shape.corner(Theme.radius.round),
			rimStroke(Theme.colors.ink, RIM + Theme.stroke.medium * 2),
			New("Frame")({
				Name = "Metal",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, -Theme.stroke.medium * 2, 1, -Theme.stroke.medium * 2),
				BackgroundTransparency = 1,
				Shape.corner(Theme.radius.round),
				rimStroke(Theme.colors.gold, RIM),
			}),
		}),
		disc(0.34, Theme.fills.gold, { ZIndex = 3 }),
	})
end

local function rays(size: number): any
	local list: { any } = {}
	for index = 1, RAYS do
		table.insert(
			list,
			New("Frame")({
				Name = "Ray",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(1, 0.075),
				Rotation = index * 180 / RAYS,
				BackgroundColor3 = Theme.colors.gold,
				BorderSizePixel = 0,
				New("UIGradient")({
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.5, 0.35),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			})
		)
	end
	return New("Frame")({
		Name = "Rays",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		list,
	})
end

local function bolts(out: number, count: number): { any }
	local list: { any } = {}
	for index = 1, count do
		local angle = index / count * 2 * math.pi
		table.insert(
			list,
			New("Frame")({
				Name = "Bolt",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5 + out * math.cos(angle), 0.5 + out * math.sin(angle)),
				Size = UDim2.fromScale(0.05, 0.05),
				BackgroundColor3 = Theme.colors.gold,
				Shape.corner(Theme.radius.round),
				Shape.outline(Theme.stroke.thin),
			})
		)
	end
	return list
end

local function line(
	place: { x: number, y: number, size: number },
	text: string,
	color: Color3?,
	gradient: Theme.Fill?
): any
	return Label({
		Text = text,
		size = place.size,
		color = color,
		gradient = gradient,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = at(place),
		Size = UDim2.fromOffset(900, place.size * 1.3),
		ZIndex = 4,
	})
end

local function View(vault: Store.Vault, present: () -> boolean): any
	local layout = if Vide.untrack(Viewport.compact) then COMPACT else REGULAR
	-- What it counts up to, from 0 to 1.
	local progress = Vide.source(0)
	local opened = Vide.source(false)
	local full = Vide.source(false)
	local isFull = vault.seconds >= vault.cap

	local handleFrame: Frame = handle()
	local raysFrame: Frame = rays(layout.rays)
	local raysScale: UIScale = New("UIScale")({ Scale = 0, Parent = raysFrame })
	local pileScale: UIScale = New("UIScale")({ Scale = 0.4 })
	local cashScale: UIScale = New("UIScale")({})
	local claimScale: UIScale = New("UIScale")({ Scale = 0 })
	local doorScale: UIScale = New("UIScale")({})

	local pile: { any } = {}
	for index, coin in PILE do
		table.insert(
			pile,
			Icon({
				name = "coin",
				size = layout.vault.size * coin.size,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(coin.x, coin.y),
				ZIndex = index,
			})
		)
	end

	local door: Frame = disc(0.8, Theme.fills.blue, {
		disc(0.82, Theme.fills.purple, {}),
		handleFrame,
		doorScale,
		-- Around its edge, so that it reads as a vault's door and turns visibly as it rolls.
		bolts(0.45, 8),
	})
	door.Name = "Door"
	door.ZIndex = 4

	local vaultFrame: Frame = New("Frame")({
		Name = "Vault",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = at(layout.vault),
		Size = UDim2.fromOffset(layout.vault.size, layout.vault.size),
		BackgroundTransparency = 1,
		ZIndex = 3,
		raysFrame,
		disc(1, Theme.fills.panelDeep, { bolts(0.455, 10) }),
		disc(0.82, Theme.fills.orange, {
			New("Frame")({
				Name = "Pile",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Heap.mark(),
				pileScale,
				pile,
			}),
		}),
		door,
	})

	local claimButton: GuiObject = Button({
		Name = "Claim",
		label = Strings.offline.claim,
		icon = "coin",
		kind = "primary",
		textSize = layout.claim.size,
		Size = UDim2.fromOffset(layout.claim.width, layout.claim.height),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = at(layout.claim),
		ZIndex = 5,
		breathe = full,
		modifier = claimScale,
		onActivated = function()
			if not full() or not present() then
				return
			end
			Net.ClaimVault.fire()
			Cues.play("VaultClaim")
			local from = vaultFrame.AbsolutePosition + vaultFrame.AbsoluteSize / 2
			for burst = 0, BURSTS - 1 do
				task.delay(burst * 0.09, Store.throwCoins, from, COINS)
			end
			Store.setVault(nil)
		end,
	})

	local function roll(info: TweenInfo)
		-- Off to the left and out of sight, so that all there is to look at is the cash.
		Motion.tween(door, info, { Position = UDim2.fromScale(-0.7, 0.5), Rotation = -260 })
		Motion.tween(doorScale, info, { Scale = 0 })
	end

	local function finish()
		if full() then
			return
		end
		opened(true)
		progress(1)
		full(true)
		Motion.pop(cashScale, 1.25)
		Motion.tween(claimScale, BURST, { Scale = 1 })
		Cues.play("VaultFull")
		if Store.inputMode() == "gamepad" then
			GuiService.SelectedObject = claimButton
		end
	end

	local function open()
		if opened() then
			return
		end
		opened(true)
		roll(ROLL)
		Motion.tween(raysScale, BURST, { Scale = 1 })
		Motion.tween(pileScale, BURST, { Scale = 1 })
		Cues.play("VaultOpen")
	end

	local function skip()
		open()
		finish()
	end

	local start = os.clock()
	local spinning = false
	local running = RunService.PreRender:Connect(function(dt)
		if Comfort.still() then
			skip()
			return
		end
		raysFrame.Rotation += SPIN_DEGREES * dt
		local passed = os.clock() - start
		if passed >= UNLOCK and not spinning then
			spinning = true
			Motion.tween(handleFrame, SPIN, { Rotation = 300 })
		end
		if passed >= OPEN then
			open()
		end
		if passed >= COUNT and not full() then
			local t = math.min((passed - COUNT) / (FULL - COUNT), 1)
			-- Slow at first, then faster and faster.
			progress(t ^ 2.2)
			if t >= 1 then
				finish()
			end
		end
	end)
	Vide.cleanup(function()
		running:Disconnect()
		if GuiService.SelectedObject == claimButton then
			GuiService.SelectedObject = nil
		end
	end)

	local away = NumberFormat.duration(vault.seconds)
	local cap = NumberFormat.duration(vault.cap)
	local canUpgrade = Vide.untrack(function()
		return (Store.upgrades().offline_vault or 1) < #Tracks.offline_vault
	end)

	return New("Frame")({
		Name = "VaultScreen",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		-- Keeps a gamepad's selection inside.
		SelectionGroup = true,
		SelectionBehaviorUp = Enum.SelectionBehavior.Stop,
		SelectionBehaviorDown = Enum.SelectionBehavior.Stop,
		SelectionBehaviorLeft = Enum.SelectionBehavior.Stop,
		SelectionBehaviorRight = Enum.SelectionBehavior.Stop,

		New("TextButton")({
			Name = "Backdrop",
			-- Covers the edges outside the safe area too.
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(3, 3),
			BackgroundColor3 = Theme.colors.backdrop,
			Selectable = false,
			Text = "",
			Activated = skip,
			Motion.animate({
				BackgroundTransparency = function()
					return if present() then 0.2 else 1
				end,
			}, Theme.motion.fade),
		}),

		New("Frame")({
			Name = "Contents",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 2,
			New("UIScale")({
				Motion.animate({
					-- Smaller when the window is too short for all of it, as the other moments that fill the screen.
					Scale = function()
						local fit = math.min((Viewport.size().Y / 2 - EDGE) / layout.reach, 1)
						return if present() then math.max(fit, 0.1) else 0
					end,
				}, Theme.motion.panelOut),
			}),

			vaultFrame,
			line(layout.title, Strings.offline.title, nil, Theme.fills.gold),
			line(layout.earned, Strings.offline.earned),
			Label({
				Name = "Cash",
				Text = function()
					return NumberFormat.cash(vault.cash * progress(), true)
				end,
				size = layout.cash.size,
				gradient = { top = Theme.colors.white, bottom = Theme.colors.mint },
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = at(layout.cash),
				Size = UDim2.fromOffset(900, layout.cash.size * 1.2),
				ZIndex = 4,
				cashScale,
			}),
			line(layout.away, Text.fill(Strings.offline.away, { time = away }), Theme.colors.muted),
			ProgressBar({
				progress = function()
					return progress() * math.min(vault.seconds / vault.cap, 1)
				end,
				fill = if isFull then Theme.fills.orange else Theme.fills.progress,
				text = function()
					return if isFull and full()
						then Text.fill(Strings.offline.full, { cap = cap })
						else Text.fill(Strings.offline.stored, {
							time = NumberFormat.duration(math.min(vault.seconds, vault.cap) * progress()),
							cap = cap,
						})
				end,
				textSize = layout.bar.size,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = at(layout.bar),
				Size = UDim2.fromOffset(layout.bar.width, layout.bar.height),
				ZIndex = 4,
			}),
			claimButton,
			if canUpgrade then line(layout.hint, Strings.offline.upgradeHint, Theme.colors.gold) else nil,
		}),
	})
end

return function(): any
	local function state(): string?
		return if Store.vault() then "open" else nil
	end
	return Vide.switch(state :: any)({
		open = function(present: any): (any, number)
			return View(Vide.untrack(Store.vault) :: Store.Vault, present), CLOSE_SECONDS
		end,
	})
end
