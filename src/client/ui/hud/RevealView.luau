--!strict
--# selene: allow(mixed_table)
-- What a rare find puts on the screen: a soft flash in its colour (Store.flash), the name and multiplier of a Prismatic
-- or Voidheart slammed across the middle (Store.reveal), with bars closing in at the top and bottom while the camera is
-- on it and the HUD is away, and a button to go and look at a find the camera couldn't go to by itself (Store.look), in
-- the notices' column at the bottom. The card that names any other find is Notices'.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Comfort = require("../../state/Comfort")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Lane = require("./Lane")
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local LookAt = require(script.Parent.Parent.Parent.juice.LookAt)
local Motion = require("../Motion")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Pressable = require("../components/Pressable")
local Reveals = require(script.Parent.Parent.Parent.play.Reveals)
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")
local Wording = require("../Wording")

local FADE = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SLAM = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local RAYS = 14
local SPIN_DEGREES = 40
local BARS = Lane.REVEAL_BARS
local RAINBOW_SECONDS = 1.6

local function colorOf(variant: string?): Color3
	local mark = if variant then Theme.variants[variant] else nil
	return if mark then mark.color else Theme.colors.gold
end

-- The colour of a variant's words, which its own can be too dark for.
local function wordsOf(variant: string?): Color3
	local mark = if variant then Theme.variants[variant] else nil
	return if mark then mark.text or mark.color else Theme.colors.gold
end

local function Flash(): any
	local frame: Frame = New("Frame")({
		Name = "Flash",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		-- Covers the edges outside the safe area too.
		Size = UDim2.fromScale(3, 3),
		BackgroundColor3 = Theme.colors.white,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = false,
	}) :: any
	Vide.effect(function()
		local flash = Store.flash()
		if flash == nil then
			return
		end
		frame.BackgroundColor3 = Color3.new(1, 1, 1):Lerp(flash.color, 0.55)
		frame.BackgroundTransparency = 1 - flash.strength
		TweenService:Create(frame, FADE, { BackgroundTransparency = 1 }):Play()
	end)
	return frame
end

local function Slam(): any
	local shown = Vide.source(nil :: Store.Reveal?)
	Vide.effect(function()
		local reveal = Store.reveal()
		if reveal then
			shown(reveal)
		end
	end)
	local function present(): boolean
		return Store.reveal() ~= nil and Store.cinematic() == nil
	end
	local function variant(): string?
		local reveal = shown()
		return if reveal then reveal.variant else nil
	end
	local hue = Vide.source(0)
	local rainbow = Vide.derive(function()
		return variant() == "prismatic"
	end)

	local rays: { any } = {}
	for index = 1, RAYS do
		table.insert(
			rays,
			New("Frame")({
				Name = "Ray",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(1, 0.06),
				Rotation = index * 180 / RAYS,
				BackgroundColor3 = function()
					return if rainbow() then Color3.fromHSV((hue() + index / RAYS) % 1, 0.75, 1) else colorOf(variant())
				end,
				BorderSizePixel = 0,
				New("UIGradient")({
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.5, 0.15),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			})
		)
	end
	local wheel: Frame = New("Frame")({
		Name = "Rays",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromOffset(900, 900),
		BackgroundTransparency = 1,
		rays,
	}) :: any
	Vide.effect(function()
		if present() then
			local spinning = RunService.PreRender:Connect(function(dt)
				if not Comfort.still() then
					wheel.Rotation += SPIN_DEGREES * dt
				end
				hue((Vide.untrack(hue) + dt / RAINBOW_SECONDS) % 1)
			end)
			Vide.cleanup(function()
				spinning:Disconnect()
			end)
		end
	end)

	local words: UIScale = New("UIScale")({}) :: any
	Vide.effect(function()
		if Store.reveal() == nil then
			return
		end
		Vide.untrack(function()
			if Comfort.still() then
				words.Scale = 1
			else
				-- Lands after the world has held still a moment.
				words.Scale = 0
				task.delay(0.6, function()
					words.Scale = 2.6
					TweenService:Create(words, SLAM, { Scale = 1 }):Play()
				end)
			end
			return nil
		end)
	end)

	local function bar(top: boolean): any
		return New("Frame")({
			Name = if top then "Top" else "Bottom",
			AnchorPoint = Vector2.new(0.5, if top then 1 else 0),
			Size = UDim2.fromScale(3, BARS * 2),
			BackgroundColor3 = Theme.colors.backdrop,
			BorderSizePixel = 0,
			Motion.animate({
				Position = function()
					local shut = if Lane.barsShut() then BARS else 0
					return if top then UDim2.fromScale(0.5, shut) else UDim2.fromScale(0.5, 1 - shut)
				end,
			}, function()
				return if Lane.barsShut() then Theme.motion.slideIn else Theme.motion.slideOut
			end),
		})
	end

	return New("TextButton")({
		Name = "Reveal",
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = Motion.linger(present, Theme.motion.slideOut.Time),
		-- A tap ends it early, and so does any camera move with it.
		Activated = function()
			LookAt.skip()
			Store.setReveal(nil)
		end,
		bar(true),
		bar(false),
		New("Frame")({
			Name = "Middle",
			BackgroundTransparency = 1,
			-- Centred, so it grows and shrinks about the middle of the screen.
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			New("UIScale")({
				Motion.animate({
					Scale = function()
						return if not present() then 0 elseif Viewport.compact() then 0.6 else 1
					end,
				}, function()
					return if present() then Theme.motion.panelIn else Theme.motion.panelOut
				end),
			}),
			wheel,
			New("Frame")({
				Name = "Words",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.45),
				Size = UDim2.fromOffset(1000, 220),
				BackgroundTransparency = 1,
				words,
				Icon({
					name = function()
						local reveal = shown()
						return if reveal and reveal.item then reveal.item else "sparkle"
					end,
					size = 120,
					AnchorPoint = Vector2.new(0.5, 1),
					Position = UDim2.new(0.5, 0, 0, 40),
				}),
				Label({
					Name = "Name",
					Text = function()
						local reveal = shown()
						if reveal == nil then
							return ""
						end
						local name = (Strings.variants :: any)[reveal.variant].name
						if reveal.item then
							local said =
								Text.fill(Strings.reveals.slam, { variant = name, item = Wording.item(reveal.item) })
							return string.upper(said)
						end
						return string.upper(Text.fill(Strings.reveals.slamUnknown, { variant = name }))
					end,
					size = 78,
					fit = true,
					color = function()
						return if rainbow() then Color3.fromHSV(hue(), 0.55, 1) else wordsOf(variant())
					end,
					stroke = 6,
					Position = UDim2.fromOffset(0, 50),
					Size = UDim2.new(1, 0, 0, 86),
				}),
				Label({
					Name = "Multiplier",
					Text = function()
						local def = Lookup.variants[variant() or "none"]
						local count = NumberFormat.commas(if def then def.multiplier else 1)
						return Text.fill(Strings.reveals.multiplier, { count = count })
					end,
					size = 52,
					color = Theme.colors.gold,
					stroke = 5,
					Position = UDim2.fromOffset(0, 140),
					Size = UDim2.new(1, 0, 0, 60),
				}),
			}),
		}),
	})
end

local function LookChip(): any
	local function present(): boolean
		local now = Lane.current()
		return Store.look() ~= nil and Store.cinematic() == nil and now.look ~= nil and not now.hidden
	end
	-- Where it last was in the column, which it keeps while it leaves.
	local top = 0
	local centre = 0
	local shown = Vide.source(nil :: Store.Look?)
	Vide.effect(function()
		local look = Store.look()
		if look then
			shown(look)
		end
	end)
	local function variant(): string
		local look = shown()
		return if look then look.variant else "golden"
	end

	return New("Frame")({
		Name = "Look",
		AnchorPoint = Vector2.new(0.5, 0),
		-- In the column the notices share, at the bottom in the middle.
		Position = function()
			local now = Lane.current()
			top = now.look or top
			centre = if now.look then now.centre else centre
			return UDim2.fromOffset(centre, top)
		end,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 60),
		BackgroundColor3 = Theme.colors.white,
		Visible = Motion.linger(present, Theme.motion.panelOut.Time),
		Shape.corner(Theme.radius.round),
		Shape.fill(Theme.fills.panel),
		New("UIStroke")({
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Thickness = 4,
			Color = function()
				return colorOf(variant())
			end,
		}),
		New("UIScale")({
			Motion.animate({
				Scale = function()
					return if not present() then 0 else Lane.layout().look / 60 * Lane.current().scale
				end,
			}, function()
				return if present() then Theme.motion.panelIn else Theme.motion.panelOut
			end),
		}),
		New("UIPadding")({ PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 8) }),
		New("UIListLayout")({
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Icon({
			name = function()
				local mark = Theme.variants[variant()]
				return if mark then mark.symbol else "sparkle"
			end,
			size = 40,
			color = Theme.colors.gold,
			LayoutOrder = 1,
		}),
		Label({
			Text = function()
				return (Strings.variants :: any)[variant()].banner
			end,
			size = 26,
			color = function()
				return wordsOf(variant())
			end,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
		}),
		Pressable({
			Name = "LookButton",
			fill = Theme.fills.gold,
			radius = 20,
			lip = 5,
			breathe = present,
			Size = UDim2.fromOffset(120, 48),
			LayoutOrder = 3,
			onActivated = Reveals.look,
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 4),
			}),
			Icon({ name = "pointer", size = 28, LayoutOrder = 1 }),
			Label({
				Text = Strings.reveals.look,
				size = 24,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
			}),
		}),
	})
end

return function(): any
	return {
		Flash(),
		Slam(),
		LookChip(),
	}
end
