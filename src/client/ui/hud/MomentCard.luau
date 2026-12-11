--!strict
--# selene: allow(mixed_table)
-- Store.moment, big at the bottom of the screen, below the player: something unlocked, or a layer opened. In build mode
-- it's above the hotbar. It takes no input, so it never gets in the way.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

local RAYS = 10
local SPIN_DEGREES = 25 -- a second

return function(): any
	-- The last one, which stays while the card leaves.
	local shown = Vide.source(nil :: Store.Moment?)
	Vide.effect(function()
		local moment = Store.moment()
		if moment then
			shown(moment)
		end
	end)

	local function present(): boolean
		return Store.moment() ~= nil
	end

	local function tint(): Color3
		local moment = shown()
		return if moment and moment.layer then Theme.layers[moment.layer].glow else Theme.colors.gold
	end

	local function fill(): Theme.Fill
		local moment = shown()
		local layer = moment and moment.layer and Theme.layers[moment.layer]
		return if layer then { top = layer.glow, bottom = layer.wall, lip = layer.wall } else Theme.fills.panel
	end

	local function text(key: "title" | "name"): () -> string
		return function()
			local moment = shown()
			return if moment then moment[key] else ""
		end
	end

	local rays: { any } = {}
	for index = 1, RAYS do
		table.insert(
			rays,
			New("Frame")({
				Name = "Ray",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(1, 0.09),
				Rotation = index * 180 / RAYS,
				BackgroundColor3 = tint,
				BorderSizePixel = 0,
				New("UIGradient")({
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.5, 0.25),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			})
		)
	end
	local wheel: Frame = New("Frame")({
		Name = "Rays",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.36),
		Size = UDim2.fromOffset(420, 420),
		BackgroundTransparency = 1,
		rays,
	})
	Vide.effect(function()
		if present() then
			local spinning = RunService.PreRender:Connect(function(dt)
				wheel.Rotation += SPIN_DEGREES * dt
			end)
			Vide.cleanup(function()
				spinning:Disconnect()
			end)
		end
	end)

	return New("Frame")({
		Name = "Moment",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = function()
			local lift = if not Store.buildActive() then 70 elseif Viewport.compact() then 150 else 250
			return UDim2.new(0.5, 0, 1, -lift)
		end,
		Size = UDim2.fromOffset(520, 210),
		BackgroundTransparency = 1,
		Visible = Motion.linger(present, Theme.motion.panelOut.Time),

		New("UIScale")({
			Motion.animate({
				Scale = function()
					return if not present() then 0 elseif Viewport.compact() then 0.62 else 1
				end,
			}, function()
				return if present() then Theme.motion.panelIn else Theme.motion.panelOut
			end),
		}),

		wheel,
		New("Frame")({
			Name = "Plate",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.fromOffset(440, 118),
			BackgroundColor3 = Theme.colors.white,
			ZIndex = 2,
			Shape.corner(26),
			Shape.fill(fill),
			Shape.outline(Theme.stroke.thick),
			Shape.bevel(26, 0.5),
			Label({
				Name = "Title",
				Text = text("title"),
				size = 28,
				color = Theme.colors.gold,
				Position = UDim2.fromOffset(16, 28),
				Size = UDim2.new(1, -32, 0, 32),
				ZIndex = 3,
			}),
			Label({
				Name = "Name",
				Text = text("name"),
				size = 46,
				fit = true,
				Position = UDim2.fromOffset(16, 58),
				Size = UDim2.new(1, -32, 0, 50),
				ZIndex = 3,
			}),
		}),
		Icon({
			name = function()
				local moment = shown()
				return if moment then moment.icon else "star"
			end,
			size = 124,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(260, 50),
			ZIndex = 4,
		}),
	})
end
