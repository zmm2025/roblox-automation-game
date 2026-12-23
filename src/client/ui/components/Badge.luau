--!strict
--# selene: allow(mixed_table)
-- A red notification dot for the top right corner of something, with "!" or how many things are waiting. A circle for
-- "!" or one digit, and a pill just wide enough for more. Its width is worked out from what it says, not left to
-- automatic sizing, which came out too wide inside a scaled button.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Label = require("./Label")
local Motion = require("../Motion")
local New = require("../New")
local Props = require("../Props")
local Shape = require("./Shape")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")

export type Props = {
	shown: () -> boolean,
	-- Shows this number instead of "!" when it's more than 0.
	count: (() -> number)?,
	[any]: any,
}

-- More than this shows as "99+".
local MOST = 99
local SIZE = 24
-- How much wider it is for each character after the first.
local WIDER = 9

return function(props: Props): any
	local function text(): string
		local count = if props.count then props.count() else 0
		local words = Strings.hud.badge
		return if count > MOST
			then Text.fill(words.more, { count = MOST })
			elseif count > 0 then tostring(count)
			else words.alert
	end
	return New("Frame")(Props.forward(props, {
		Name = "Badge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -4, 0, 4),
		Size = function()
			return UDim2.fromOffset(SIZE + WIDER * (#text() - 1), SIZE)
		end,
		ZIndex = 6,
		BackgroundColor3 = Theme.colors.white,
		Shape.corner(Theme.radius.round),
		Shape.fill(Theme.fills.red),
		Shape.outline(3),
		New("UIScale")({
			Motion.animate({
				Scale = function()
					return if props.shown() then 1 else 0
				end,
			}, Theme.motion.panelIn),
		}),
		Label({
			Text = text,
			size = 18,
			stroke = 0,
			Size = UDim2.fromScale(1, 1),
		}),
	}))
end
