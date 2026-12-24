--!strict
--# selene: allow(mixed_table)
-- Store.moment, big at the bottom of the screen, below the player: something new. In build mode it's above the hotbar.
-- It goes by itself, or sooner with a tap.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Comfort = require("../../state/Comfort")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Lane = require("./Lane")
local MomentLayout = require("./MomentLayout")
local Motion = require("../Motion")
local New = require("../New")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Theme = require("../Theme")
local TouchArea = require("../components/TouchArea")
local Vide = require(ReplicatedStorage.Packages.Vide)

local RAYS = 10
-- The icons, when there's one and when there are two.
local ONE, TWO = 124, 104
local SPIN_DEGREES = 25 -- a second
local BUMP = TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, 0.08)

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
		-- Only while it has the notices' place (see NoticeTurn). A rare find's moment goes over it.
		return Store.moment() ~= nil and Lane.cardKind() == "moment" and Store.reveal() == nil
	end

	local function text(key: "title" | "name"): () -> string
		return function()
			local moment = shown()
			return if moment then moment[key] else ""
		end
	end

	local function note(): string?
		local moment = shown()
		return if moment then moment.note else nil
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
				BackgroundColor3 = Theme.colors.gold,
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
		Position = UDim2.new(0.5, 0, 0, 76),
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

	-- Where it last was in the notices' column, which it keeps while it leaves.
	local at = UDim2.new(0.5, 0, 1, -70)
	local function cardScale(): number
		return Lane.cardScale("moment") * Lane.current().scale
	end
	return New("Frame")({
		Name = "Moment",
		AnchorPoint = Vector2.new(0.5, 1),
		-- Its plate's foot, with the note hanging under it, at the foot of the card's place in the column.
		Position = function()
			local now = Lane.current()
			if now.card and Lane.cardKind() == "moment" then
				at = UDim2.fromOffset(
					now.centre,
					now.card + (Lane.MOMENT_HEIGHT - MomentLayout.NOTE_UNDER) * cardScale()
				)
			end
			return at
		end,
		Size = UDim2.fromOffset(520, MomentLayout.CARD),
		BackgroundTransparency = 1,
		Visible = Motion.linger(present, Theme.motion.panelOut.Time),

		New("UIScale")({
			Motion.animate({
				Scale = function()
					return if not present() then 0 else cardScale()
				end,
			}, function()
				return if present() then Theme.motion.panelIn else Theme.motion.panelOut
			end),
		}),

		wheel,
		New("TextButton")({
			Name = "Plate",
			Text = "",
			AutoButtonColor = false,
			-- A gamepad would stop on it. It goes by itself soon enough.
			Selectable = false,
			Activated = Store.dismissMoment,
			TouchArea.mark(),
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.fromOffset(440, MomentLayout.PLATE),
			BackgroundColor3 = Theme.colors.white,
			ZIndex = 2,
			Shape.corner(26),
			Shape.fill(Theme.fills.panel),
			Shape.outline(Theme.stroke.thick),
			Shape.bevel(26, 0.5),
			-- One under the other, from under the pictures. The plate is as tall as they and the note need.
			New("Frame")({
				Name = "Words",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 3,
				New("UIPadding")({ PaddingTop = UDim.new(0, MomentLayout.TOP) }),
				New("UIListLayout")({
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Label({
					Name = "Title",
					Text = text("title"),
					size = MomentLayout.TITLE.size,
					color = Theme.colors.gold,
					Size = UDim2.new(1, -32, 0, MomentLayout.TITLE.height),
					LayoutOrder = 1,
					ZIndex = 3,
				}),
				Label({
					Name = "Name",
					Text = text("name"),
					size = MomentLayout.NAME.size,
					-- One line, drawn smaller when it is long: a second line would go behind the note.
					shrink = MomentLayout.NAME.width,
					Size = UDim2.new(1, -32, 0, MomentLayout.NAME.height),
					LayoutOrder = 2,
					ZIndex = 3,
				}),
			}),
			-- Over the bottom edge.
			New("Frame")({
				Name = "Note",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 1, MomentLayout.NOTE.below),
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, MomentLayout.NOTE.height),
				BackgroundColor3 = Theme.colors.white,
				ZIndex = 4,
				Visible = function()
					return note() ~= nil
				end,
				Shape.corner(Theme.radius.round),
				Shape.fill(Theme.fills.green),
				Shape.outline(Theme.stroke.thick),
				New("UIPadding")({ PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 18) }),
				New("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 6),
				}),
				Icon({ name = "sparks", size = 28, LayoutOrder = 1 }),
				Label({
					Name = "Words",
					Text = function()
						return note() or ""
					end,
					size = 24,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromScale(0, 1),
					LayoutOrder = 2,
				}),
			}),
		}),
		New("Frame")({
			Name = "Icons",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, MomentLayout.ICONS_AT),
			Size = UDim2.fromOffset(420, ONE),
			BackgroundTransparency = 1,
			ZIndex = 4,
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 22),
			}),
			function()
				local moment = shown()
				local icons = {}
				for index, name in (if moment then moment.icons else {}) :: { string } do
					table.insert(
						icons,
						Icon({
							name = name,
							size = if moment and #moment.icons > 1 then TWO else ONE,
							LayoutOrder = index,
							-- Each lands with a bump.
							New("UIScale")({
								Vide.action(function(scale)
									if not Comfort.still() then
										(scale :: UIScale).Scale = 0.2
										TweenService:Create(scale, BUMP, { Scale = 1 }):Play()
									end
								end),
							}),
						})
					)
				end
				return icons
			end,
		}),
	})
end
