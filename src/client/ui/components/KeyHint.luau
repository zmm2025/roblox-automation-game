--!strict
--# selene: allow(mixed_table)
-- Shows which key or gamepad button does an action, for whatever the player is using. Shows nothing on touch.
--   KeyHint { action = "ToggleBuild", size = 24 }

local UserInputService = game:GetService("UserInputService")

local Actions = require("../../input/Actions")
local Label = require("./Label")
local New = require("../New")
local Props = require("../Props")
local Shape = require("./Shape")
local Store = require("../../state/Store")
local Theme = require("../Theme")

export type Props = {
	-- An action from input/Actions.
	action: string,
	size: number,
	[any]: any,
}

-- For keys whose own name is too long.
local SHORT: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.LeftControl] = "Ctrl",
	[Enum.KeyCode.Escape] = "Esc",
}

local function keyName(key: Enum.KeyCode): string
	local name = SHORT[key] or UserInputService:GetStringForKeyCode(key)
	return if name ~= "" then name else key.Name
end

return function(props: Props): any
	local size = props.size
	local action = Actions.find(props.action)

	local keyboard = action.keyboard[1]
	local keyText = ""
	if keyboard then
		keyText = keyName(keyboard.key)
		if keyboard.modifier then
			keyText = `{keyName(keyboard.modifier)}+{keyText}`
		end
	end
	local button = action.gamepad[1]

	return New("Frame")(Props.forward(props, {
		Name = "KeyHint",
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
			New("UIPadding")({ PaddingLeft = UDim.new(0, size * 0.24), PaddingRight = UDim.new(0, size * 0.24) }),
			Label({
				Text = keyText,
				size = size * 0.8,
				font = "bodyHeavy",
				color = Theme.colors.ink,
				AutomaticSize = Enum.AutomaticSize.X,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0),
				Size = UDim2.fromScale(0, 1),
			}),
		}),

		New("ImageLabel")({
			Name = "GamepadButton",
			Size = UDim2.fromOffset(size * 1.15, size * 1.15),
			BackgroundTransparency = 1,
			Image = if button then UserInputService:GetImageForKeyCode(button.key) else "",
			Visible = function()
				return button ~= nil and Store.inputMode() == "gamepad"
			end,
		}),
	}))
end
