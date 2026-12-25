--!strict
--# selene: allow(mixed_table)
-- What goes over the screen while a layer opens: black bars, a flash of the new layer's light, and its title.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Comfort = require("../../state/Comfort")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)

local BAR = 0.06 -- of the screen's height
-- More than there is past any edge of the safe area.
local INSET = 160
local SLIDE = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FLASH = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FADE = TweenInfo.new(0.4, Enum.EasingStyle.Linear)
local SLAM = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local LEAVE = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

return function(): any
	-- The last one, which stays while it leaves.
	local shown = Vide.source(nil :: Store.Cinematic?)
	local flash: Frame = New("Frame")({
		Name = "Flash",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(3, 3),
		BackgroundTransparency = 1,
		ZIndex = 1,
	})

	local function stage(): string?
		local cinematic = Store.cinematic()
		-- The title on joining has its own screen.
		if cinematic == nil or cinematic.stage == "title" or cinematic.stage == "leave" then
			return nil
		end
		return cinematic.stage
	end
	local function palette(): Theme.Layer
		local cinematic = shown()
		return Theme.layers[if cinematic then cinematic.layer else 1]
	end

	local last: string? = nil
	Vide.effect(function()
		local cinematic = Store.cinematic()
		if cinematic then
			shown(cinematic)
		end
		local now = stage()
		if now == last then
			return
		end
		last = now
		flash.BackgroundColor3 = Vide.untrack(palette).glow
		if Comfort.still() then
			-- A plain fade to dark and back, with nothing bright.
			flash.BackgroundColor3 = Theme.colors.ink
			TweenService:Create(flash, FADE, { BackgroundTransparency = if now == "ride" then 0 else 1 }):Play()
		elseif now == "ride" then
			flash.BackgroundTransparency = 0.15
			Motion.tween(flash, FLASH, { BackgroundTransparency = 1 })
		elseif now == "arrive" then
			-- Softer, as it isn't long since the last.
			flash.BackgroundTransparency = 0.55
			Motion.tween(flash, FLASH, { BackgroundTransparency = 1 })
		end
	end)

	local function bar(name: string, atBottom: boolean): any
		return New("Frame")({
			Name = name,
			BackgroundColor3 = Theme.colors.ink,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, if atBottom then 1 else 0),
			ZIndex = 2,
			Motion.animate({
				Position = function()
					local out = if stage() then 0 else 1
					local side = if atBottom then 1 else -1
					return UDim2.new(0.5, 0, (if atBottom then 1 else 0) + side * out * BAR, side * out * INSET)
				end,
			}, SLIDE),
			-- Past the edges of the safe area too.
			Size = UDim2.fromScale(3, BAR),
			New("Frame")({
				Name = "More",
				BackgroundColor3 = Theme.colors.ink,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0, if atBottom then 0 else 1),
				Position = UDim2.fromScale(0, if atBottom then 1 else 0),
				Size = UDim2.fromScale(1, 2),
			}),
		})
	end

	local function slam(when: string, children: any): any
		local function present(): boolean
			return stage() == when
		end
		return New("Frame")({
			Name = when,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.26),
			Size = UDim2.fromScale(1, 0.4),
			BackgroundTransparency = 1,
			ZIndex = 3,
			Visible = Motion.linger(present, LEAVE.Time),
			New("UIScale")({
				Motion.animate({
					Scale = function()
						-- It stays up for a moment as it leaves, which with reduced motion must not show it big.
						return if present() or Comfort.still() then 1 else 2.2
					end,
				}, function()
					return if present() then SLAM else LEAVE
				end),
			}),
			children,
		})
	end

	return New("Frame")({
		Name = "Breakthrough",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		flash,
		bar("Top", false),
		bar("Bottom", true),
		slam("rumble", {
			Label({
				Text = Strings.breakthrough.rumble,
				size = 54,
				fit = true,
				color = Theme.colors.gold,
				stroke = 4,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.8, 0.22),
			}),
		}),
		slam("arrive", {
			Label({
				Name = "Number",
				Text = function()
					local cinematic = shown()
					return Text.fill(Strings.breakthrough.number, { layer = if cinematic then cinematic.layer else 1 })
				end,
				size = 48,
				fit = true,
				stroke = 4,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(0.5, 0.3),
				Size = UDim2.fromScale(0.5, 0.2),
			}),
			Label({
				Name = "Title",
				Text = function()
					local cinematic = shown()
					return if cinematic then string.upper(Strings.layers[cinematic.layer].name) else ""
				end,
				size = 100,
				fit = true,
				stroke = 6,
				color = function()
					return palette().glow
				end,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.86, 0.38),
			}),
			Label({
				Name = "Subtitle",
				Text = function()
					local cinematic = shown()
					return if cinematic then Strings.layers[cinematic.layer].subtitle else ""
				end,
				size = 30,
				fit = true,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0.72),
				Size = UDim2.fromScale(0.7, 0.12),
			}),
		}),
	})
end
