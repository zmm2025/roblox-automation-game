--!strict
--# selene: allow(mixed_table)
-- Friend Boost, beside the cash while there is any: two people and how much more every sale pays ("+10%"), as the server
-- says. Only a readout, not a button. CashDisplay places it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Chip = require("../components/Chip")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Props = require("../Props")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../Theme")
local Tooltip = require("../components/Tooltip")
local Wording = require("../Wording")

export type Props = {
	height: number,
	[any]: any,
}

return function(props: Props): any
	local height = props.height
	return Chip(Props.forward(props, {
		Name = "FriendBoost",
		height = height,
		fill = Theme.fills.green,
		stroke = Theme.stroke.thin,
		Active = true,
		Visible = function()
			return Store.friendBoost() > 0
		end,
		Tooltip.attach(Strings.friends.tip),
		New("UIScale")({ Motion.popWhen(Store.friendBoost, 1.3) }),
		Icon({ name = "friends", size = height * 0.82, LayoutOrder = 1 }),
		Label({
			Text = function()
				return Wording.friendBoost(Store.friendBoost())
			end,
			size = math.max(height * 0.62, Theme.text.tiny),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
		}),
	}))
end
