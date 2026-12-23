--!strict
--# selene: allow(mixed_table)
-- Shows which key or gamepad button does an action, for whatever the player is using. Shows nothing on touch.
--   KeyHint { action = "ToggleBuild", size = 24 }

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Actions = require("../../input/Actions")
local Label = require("./Label")
local New = require("../New")
local Props = require("../Props")
local Shape = require("./Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")

export type Props = {
	-- An action from input/Actions.
	action: string,
	size: number,
	-- Shown only on a gamepad, and takes no room otherwise: for an action whose key the keyboard hint doesn't show there.
	gamepadOnly: boolean?,
	[any]: any,
}

-- For keys whose own name is too long, or blank: Space's own string is a space, which drew an empty keycap.
local SHORT: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.LeftControl] = Strings.keys.ctrl,
	[Enum.KeyCode.Escape] = Strings.keys.esc,
	[Enum.KeyCode.Space] = Strings.keys.space,
	[Enum.KeyCode.Return] = Strings.keys.enter,
}

local function keyName(key: Enum.KeyCode): string
	local name = SHORT[key] or (string.gsub(UserInputService:GetStringForKeyCode(key), "%s", ""))
	return if name ~= "" then name else key.Name
end

return function(props: Props): any
	local size = props.size
	local action = Actions.find(props.action)

	local keyboard = if props.gamepadOnly then nil else action.keyboard[1]
	local keyText = ""
	if keyboard then
		keyText = keyName(keyboard.key)
		if keyboard.modifier then
			keyText = Text.fill(Strings.keys.combo, { modifier = keyName(keyboard.modifier), key = keyText })
		end
	end
	local button = action.gamepad[1]
	local images = {}
	if button then
		for index, key in { button.modifier or button.key, button.key } do
			if index == 1 or button.modifier then
				table.insert(
					images,
					New("ImageLabel")({
						Size = UDim2.fromOffset(size, size),
						BackgroundTransparency = 1,
						Image = UserInputService:GetImageForKeyCode(key),
						LayoutOrder = index,
					})
				)
			end
		end
	end

	return New("Frame")(Props.forward(props, {
		Name = "KeyHint",
		Visible = if props.gamepadOnly
			then function()
				return Store.inputMode() == "gamepad"
			end
			else nil,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,

		New("Frame")({
			Name = "Key",
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = Theme.colors.white,
			Visible = function()
				return keyboard ~= nil and Store.inputMode() == "mouse"
			end,
			Shape.corner(size * 0.3),
			Shape.fill(Theme.fills.white),
			Shape.outline(2),
			New("UIListLayout")({ HorizontalAlignment = Enum.HorizontalAlignment.Center }),
			New("UIPadding")({ PaddingLeft = UDim.new(0, size * 0.24), PaddingRight = UDim.new(0, size * 0.24) }),
			Label({
				Text = keyText,
				size = size * 0.8,
				font = "bodyHeavy",
				color = Theme.colors.ink,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
			}),
		}),

		New("Frame")({
			Name = "GamepadButtons",
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, size),
			BackgroundColor3 = Theme.colors.ink,
			Shape.corner(size * 0.4),
			Shape.outline(3),
			New("UIListLayout")({ FillDirection = Enum.FillDirection.Horizontal }),
			images,
			Visible = function()
				return button ~= nil and Store.inputMode() == "gamepad"
			end,
		}),
	}))
end
