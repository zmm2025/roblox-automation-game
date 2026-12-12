--!strict
--# selene: allow(mixed_table)
-- Under the power meter: the player's Hyper Vein while it's up, with its hits and time, and their overcharged floor.
-- Side by side, or one over the other where there isn't room (see TopRow).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Chip = require("../components/Chip")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Props = require("../Props")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")

export type Props = {
	height: number,
	stacked: (() -> boolean)?,
	[any]: any,
}

local BoostChips = {}

-- What each chip says, while it's up.
function BoostChips.texts(): ({ string }?, { string }?)
	local vein, overcharge = Store.vein(), Store.overcharge()
	local veinTexts = if vein
		then {
			Text.fill(Strings.pickaxe.richVein.chip, { count = vein.hits, target = vein.needed }),
			NumberFormat.time(vein.secondsLeft),
		}
		else nil
	local chargeTexts = if overcharge
		then {
			Text.fill(Strings.pickaxe.richVein.overchargeChip, { floor = overcharge.floor }),
			NumberFormat.time(overcharge.secondsLeft),
		}
		else nil
	return veinTexts, chargeTexts
end

local function hits(): number
	local vein = Store.vein()
	return if vein then vein.hits else 0
end

local function isCharged(): boolean
	return Store.overcharge() ~= nil
end

function BoostChips.View(props: Props): any
	local height = props.height
	local stacked = props.stacked or function()
		return false
	end
	return New("Frame")(Props.forward(props, {
		Name = "BoostChips",
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, height),
		New("UIListLayout")({
			FillDirection = function()
				return if stacked() then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal
			end,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = function()
				return UDim.new(0, if stacked() then 6 else 8)
			end,
		}),

		Chip({
			Name = "Vein",
			height = height,
			fill = Theme.fills.pink,
			LayoutOrder = 1,
			Visible = function()
				return Store.vein() ~= nil
			end,
			New("UIScale")({ Motion.popWhen(hits, 1.2) }),
			Icon({ name = "pickaxe", size = height * 0.82, LayoutOrder = 1 }),
			Label({
				size = height * 0.5,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
				Text = function()
					local vein = Store.vein()
					return if vein
						then Text.fill(Strings.pickaxe.richVein.chip, { count = vein.hits, target = vein.needed })
						else ""
				end,
			}),
			Label({
				size = height * 0.5,
				color = Theme.colors.gold,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 3,
				Text = function()
					local vein = Store.vein()
					return if vein then NumberFormat.time(vein.secondsLeft) else ""
				end,
			}),
		}),

		Chip({
			Name = "Overcharge",
			height = height,
			fill = Theme.fills.blue,
			LayoutOrder = 2,
			Visible = isCharged,
			New("UIScale")({ Motion.popWhen(isCharged, 1.3) }),
			Icon({ name = "bolt", size = height * 0.82, LayoutOrder = 1 }),
			Label({
				size = height * 0.5,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
				Text = function()
					local overcharge = Store.overcharge()
					return if overcharge
						then Text.fill(Strings.pickaxe.richVein.overchargeChip, { floor = overcharge.floor })
						else ""
				end,
			}),
			Label({
				size = height * 0.5,
				color = Theme.colors.gold,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 3,
				Text = function()
					local overcharge = Store.overcharge()
					return if overcharge then NumberFormat.time(overcharge.secondsLeft) else ""
				end,
			}),
		}),
	}))
end

return BoostChips
