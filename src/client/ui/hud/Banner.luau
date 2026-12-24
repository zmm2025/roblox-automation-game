--!strict
--# selene: allow(mixed_table)
-- Store.banner: one slim strip that drops in under Roblox's top bar for a few seconds and goes by itself. A server event
-- starting, or someone's very rare find. It is the only thing that comes up there, it is never up with a card or a
-- reveal (Store waits its turn), and the event's chip in the top row says what the event does for as long as it runs,
-- so the banner need not stay.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Placed = require("./Placed")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

local REGULAR = { height = 64, icon = 50, title = 25, text = 16 }
local COMPACT = { height = 42, icon = 32, title = 16, text = 13 }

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
	local up = Motion.linger(present, Theme.motion.slideOut.Time)
	-- The guide's line, where the banner would go over it, is away until the banner has gone.
	Vide.effect(function()
		Placed.bannerUp(up())
	end)
	Vide.cleanup(function()
		Placed.bannerUp(false)
	end)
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
		Size = function()
			local banner = Placed.now().banner
			return UDim2.fromOffset(banner.right - banner.left, banner.bottom - banner.top)
		end,
		BackgroundColor3 = Theme.colors.white,
		Visible = up,
		Motion.animate({
			Position = function()
				local banner = Placed.now().banner
				return UDim2.fromOffset(banner.left, if present() then banner.top else -layout.height - 8)
			end,
		}, function()
			return if present() then Theme.motion.slideIn else Theme.motion.slideOut
		end),
		Shape.corner(layout.height * 0.3),
		Shape.fill(fill),
		Shape.outline(Theme.stroke.medium),
		New("UIScale")({ Motion.popWhen(id, 1.08) }),

		Icon({
			name = function()
				local banner = shown()
				return if banner then banner.icon else "star"
			end,
			size = layout.icon,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, pad, 0.5, 0),
		}),
		-- The two lines, one over the other, in the middle of the strip beside the icon.
		New("Frame")({
			Name = "Lines",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(right, 0),
			Size = UDim2.new(1, -right - pad, 1, 0),
			New("UIListLayout")({
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 2),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Label({
				Name = "Title",
				LayoutOrder = 1,
				Text = function()
					local banner = shown()
					return if banner then banner.title else ""
				end,
				size = layout.title,
				fit = true,
				Size = UDim2.new(1, 0, 0, layout.title),
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
			Label({
				Name = "Text",
				LayoutOrder = 2,
				Text = function()
					local banner = shown()
					return if banner then banner.text else ""
				end,
				size = layout.text,
				fit = true,
				color = Theme.colors.white,
				Size = UDim2.new(1, 0, 0, layout.text + 2),
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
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
