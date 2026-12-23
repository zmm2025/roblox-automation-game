--!strict
--# selene: allow(mixed_table)
-- The Rush Quest in one slim line while building, under the Core Quest's slim line and as wide: what it asks for, how
-- far along it is, on a phone under it, and the time left draining along its foot. It goes slim and comes back with the Core Quest card, so
-- the two always match. When it ends it shows how, as the card does. Pressing it does what pressing the card does.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudLayout = require("../HudLayout")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Pressable = require("../components/Pressable")
local ProgressBar = require("../components/ProgressBar")
local Props = require("../Props")
local Shape = require("../components/Shape")
local CardGoals = require("./CardGoals")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)

export type Props = {
	compact: boolean,
	onActivated: () -> (),
	[any]: any,
}

-- The timer turns red near the end.
local HURRY_SECONDS = 30

return function(props: Props): any
	local look = HudLayout.of(props.compact).order
	local width, height = look.width, look.slim
	-- On a phone the goal has the line to itself, over the bar, and the card is as wide as the goal needs: see CardGoals.
	local tall = if props.compact then CardGoals.COMPACT else nil
	local lip = if tall then tall.lip else 4
	local face = height - lip
	local icon = if tall then tall.icon else math.floor(face * 0.8)
	local pad = if tall then tall.pad else math.floor(face * 0.14)
	local bar = math.floor(width * 0.34)
	local textSize = if tall then tall.text else 18
	local left = pad + icon + pad
	local barAt = if tall then UDim2.fromOffset(left + 2, tall.bar) else UDim2.new(1, -pad, 0.5, 0)
	local barAnchor = if tall then Vector2.zero else Vector2.new(1, 0.5)

	-- The last one, which stays while the line goes.
	local shown = Vide.source(nil :: Store.Rush?)
	Vide.effect(function()
		local rush = Store.rush()
		if rush then
			shown(rush)
		end
	end)
	local function won(): boolean
		local rush = shown()
		return rush ~= nil and rush.won == true
	end
	local function missed(): boolean
		local rush = shown()
		return rush ~= nil and rush.missed == true
	end

	-- On a phone the goal and its bar are a block of their own beside the picture, one over the other.
	local function block(words: { any }): any
		return if tall
			then New("Frame")({
				Name = "Goal",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				words,
			})
			else words
	end

	return Pressable(Props.forward(props, {
		Name = "RushSlim",
		Size = if tall
			then function()
				return UDim2.fromOffset(CardGoals.width(true), height)
			end
			else UDim2.fromOffset(width, height),
		onActivated = props.onActivated,
		radius = face * 0.4,
		lip = lip,
		fill = function()
			return if won() then Theme.fills.green elseif missed() then Theme.fills.disabled else Theme.fills.orange
		end,
		modifier = New("UIScale")({ Motion.popWhen(won, 1.08) }),
		tooltip = function(): string?
			return if won() or missed() then nil else Strings.hud.orderCard.hint
		end,

		Icon({
			name = function()
				local rush = shown()
				return if rush == nil or rush.missed then "clock" elseif rush.won then "trophy" else rush.item
			end,
			size = icon,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, pad, 0.5, 0),
		}),
		block({
			Label({
				Name = "Title",
				Text = function()
					return CardGoals.rush(shown())
				end,
				size = textSize,
				shrink = if tall
					then function()
						return CardGoals.width(true) - left - pad
					end
					else width - left - bar - pad * 2,
				-- On a phone over its bar, and in the middle once it has ended and there is no bar.
				AnchorPoint = function()
					return if tall and not (won() or missed()) then Vector2.zero else Vector2.new(0, 0.5)
				end,
				Position = function()
					return if tall and not (won() or missed())
						then UDim2.fromOffset(left, tall.title)
						else UDim2.new(0, left, 0.5, 0)
				end,
				Size = function()
					local room = if tall or won() or missed() then pad else bar + pad * 2
					return UDim2.new(1, -left - room, 0, textSize + 4)
				end,
				TextXAlignment = Enum.TextXAlignment.Left,
				New("UITextSizeConstraint")({ MaxTextSize = textSize }),
			}),
			ProgressBar({
				Name = "Progress",
				AnchorPoint = barAnchor,
				Position = barAt,
				-- A little shorter than the Core Quest's, for the time under it.
				Size = if tall
					then UDim2.new(1, -left - pad - 4, 0, tall.barHeight - 1)
					else UDim2.fromOffset(bar, math.floor(face * 0.6)),
				textSize = if tall then tall.barText else 16,
				fill = Theme.fills.progress,
				Visible = function()
					return not (won() or missed())
				end,
				progress = function()
					local rush = shown()
					return if rush then rush.sold / math.max(rush.count, 1) else 0
				end,
				text = function()
					local rush = shown()
					if rush == nil then
						return ""
					end
					return Text.fill(Strings.orders.rush.progress, {
						count = NumberFormat.commas(math.min(rush.sold, rush.count)),
						target = NumberFormat.commas(rush.count),
					})
				end,
			}),
			-- The time left, draining along its foot.
			New("Frame")({
				Name = "Timer",
				BackgroundColor3 = Theme.colors.track,
				AnchorPoint = Vector2.new(0, 1),
				Position = if tall then UDim2.new(0, left + 2, 1, -2) else UDim2.new(0, face * 0.4, 1, -2),
				Size = if tall then UDim2.new(1, -left - pad - 4, 0, 3) else UDim2.new(1, -face * 0.8, 0, 4),
				Visible = function()
					return not (won() or missed())
				end,
				Shape.corner(Theme.radius.round),
				New("Frame")({
					Name = "Left",
					BorderSizePixel = 0,
					BackgroundColor3 = function()
						local rush = shown()
						return if rush and rush.secondsLeft <= HURRY_SECONDS
							then Theme.colors.danger
							else Theme.colors.gold
					end,
					Motion.animate({
						Size = function()
							local rush = shown()
							local share = if rush then rush.secondsLeft / math.max(rush.seconds, 1) else 0
							return UDim2.fromScale(math.clamp(share, 0, 1), 1)
						end,
					}, Theme.motion.bar),
					Shape.corner(Theme.radius.round),
				}),
			}),
		}),
	}))
end
