--!strict
--# selene: allow(mixed_table)
-- The Core Quest in one slim line, where the card is while building: what to sell, and how far along it is, which on a
-- phone is under it, so that the goal has room to be read. Build mode needs the room the whole card takes, but the quest
-- is what the building is for, so it stays in sight. Pressing it does what pressing the card does: claims a quest that is
-- done, breaks through when the layer is, and otherwise `onActivated`. A claim is answered as it is on the card: see
-- QuestLook.

local HudLayout = require("../HudLayout")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Pressable = require("../components/Pressable")
local ProgressBar = require("../components/ProgressBar")
local Props = require("../Props")
local QuestLook = require("./QuestLook")
local Shape = require("../components/Shape")
local CardGoals = require("./CardGoals")
local Store = require("../../state/Store")
local Theme = require("../Theme")

export type Props = {
	compact: boolean,
	onActivated: () -> (),
	[any]: any,
}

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

	local function progress(): number
		local order = Store.order()
		return if order then order.progress else 0
	end

	-- On a phone the goal and its bar are a block of their own beside the picture, one over the other.
	local function block(words: { any }): any
		return if tall
			then New("Frame")({
				Name = "Goal",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(0, tall.lower),
				Size = UDim2.fromScale(1, 1),
				words,
			})
			else words
	end

	return Pressable(Props.forward(props, {
		Name = "OrderSlim",
		Size = if tall
			then function()
				return UDim2.fromOffset(CardGoals.width(true), height)
			end
			else UDim2.fromOffset(width, height),
		onActivated = function()
			QuestLook.press(props.onActivated)
		end,
		radius = face * 0.4,
		lip = lip,
		fill = QuestLook.fill,
		breathe = QuestLook.waiting,
		tooltip = QuestLook.tooltip,
		modifier = QuestLook.pop(),

		Icon({
			name = QuestLook.icon,
			size = icon,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, pad, 0.5, 0),
		}),
		block({
			Label({
				Name = "Title",
				Text = function()
					return CardGoals.order(Store.order(), Store.questPhase())
				end,
				size = textSize,
				shrink = if tall
					then function()
						return CardGoals.width(true) - left - pad
					end
					else width - left - bar - pad * 2,
				AnchorPoint = if tall then Vector2.zero else Vector2.new(0, 0.5),
				Position = if tall then UDim2.fromOffset(left, tall.title) else UDim2.new(0, left, 0.5, 0),
				Size = if tall
					then UDim2.new(1, -left - pad, 0, textSize + 4)
					else UDim2.new(1, -left - bar - pad * 2, 0, textSize + 4),
				TextXAlignment = Enum.TextXAlignment.Left,
				New("UITextSizeConstraint")({ MaxTextSize = textSize }),
			}),
			ProgressBar({
				Name = "Progress",
				AnchorPoint = barAnchor,
				Position = barAt,
				Size = if tall
					then UDim2.new(1, -left - pad - 4, 0, tall.barHeight)
					else UDim2.fromOffset(bar, math.floor(face * 0.6)),
				textSize = if tall then tall.barText else 16,
				fill = QuestLook.barFill,
				Visible = function()
					return not QuestLook.waiting()
				end,
				New("UIScale")({ Motion.popWhen(progress, 1.1) }),
				progress = QuestLook.share,
				text = QuestLook.count,
			}),
			-- What pressing it does, once the quest or the layer is done.
			New("Frame")({
				Name = "Claim",
				AnchorPoint = barAnchor,
				Position = barAt,
				Size = if tall
					then UDim2.new(1, -left - pad - 4, 0, tall.barHeight + 2)
					else UDim2.fromOffset(bar, math.floor(face * 0.7)),
				BackgroundColor3 = Theme.colors.white,
				Visible = QuestLook.waiting,
				Shape.corner(Theme.radius.round),
				Shape.fill(QuestLook.buttonFill),
				Shape.outline(Theme.stroke.thin),
				Label({
					Text = QuestLook.button,
					size = textSize,
					shrink = if tall
						then function()
							return CardGoals.width(true) - left - pad - 14
						end
						else bar - 10,
					Position = UDim2.fromOffset(4, 0),
					Size = UDim2.new(1, -8, 1, 0),
				}),
			}),
		}),
		QuestLook.flash(face * 0.4),
	}))
end
