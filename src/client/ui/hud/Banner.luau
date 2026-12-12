--!strict
--# selene: allow(mixed_table)
-- Store.banner, big across the upper middle of the screen for a few seconds: a server event starting, or someone's very
-- rare find. It drops in, and goes by itself.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

local REGULAR = { width = 620, height = 112, icon = 92, title = 44, text = 24, top = 0.2 }
local COMPACT = { width = 400, height = 72, icon = 58, title = 28, text = 15, top = 0.16 }

local function Card(layout: typeof(REGULAR)): any
	-- The last one, which stays while it leaves.
	local shown = Vide.source(nil :: Store.Banner?)
	Vide.effect(function()
		local banner = Store.banner()
		if banner then
			shown(banner)
		end
	end)
	local function present(): boolean
		-- After a rare find's reveal.
		return Store.banner() ~= nil and Store.cinematic() == nil and Store.reveal() == nil
	end
	local function id(): number
		local banner = Store.banner()
		return if banner then banner.id else 0
	end
	local function fill(): Theme.Fill
		local banner = shown()
		return (Theme.fills :: any)[if banner then banner.fill else "pink"] or Theme.fills.pink
	end
	local pad = layout.height * 0.1
	local right = layout.icon + pad * 2

	return New("Frame")({
		Name = "Banner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(layout.width, layout.height),
		BackgroundColor3 = Theme.colors.white,
		Visible = Motion.linger(present, Theme.motion.slideOut.Time),
		Motion.animate({
			Position = function()
				return if present() then UDim2.fromScale(0.5, layout.top) else UDim2.new(0.5, 0, 0, -layout.height)
			end,
		}, function()
			return if present() then Theme.motion.slideIn else Theme.motion.slideOut
		end),
		Shape.corner(Theme.radius.large),
		Shape.fill(fill),
		Shape.outline(Theme.stroke.thick),
		New("UIScale")({ Motion.popWhen(id, 1.12) }),

		Icon({
			name = function()
				local banner = shown()
				return if banner then banner.icon else "star"
			end,
			size = layout.icon,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, pad, 0.5, 0),
		}),
		Label({
			Name = "Title",
			Text = function()
				local banner = shown()
				return if banner then banner.title else ""
			end,
			size = layout.title,
			fit = true,
			Position = UDim2.fromOffset(right, pad),
			Size = UDim2.new(1, -right - pad, 0, layout.title),
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
		Label({
			Name = "Text",
			Text = function()
				local banner = shown()
				return if banner then banner.text else ""
			end,
			size = layout.text,
			fit = true,
			color = Theme.colors.white,
			Position = UDim2.fromOffset(right, pad + layout.title + 4),
			Size = UDim2.new(1, -right - pad, 0, layout.text + 2),
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
	})
end

return function(): any
	return Vide.switch(Viewport.compact)({
		[true] = function()
			return Card(COMPACT)
		end,
		[false] = function()
			return Card(REGULAR)
		end,
	})
end
