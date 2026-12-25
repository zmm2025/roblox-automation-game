--!strict
--# selene: allow(mixed_table)
-- Shows which key or gamepad button does an action as things stand, for whatever the player is using: Upgrade is Y in
-- build mode and the d-pad's right outside it. Shows nothing, and takes no room, while no key does it and on touch, but
-- for `round`.
--   KeyHint { action = "ToggleBuild", size = 24 }

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Actions = require("../../input/Actions")
local Hints = require("../../input/Hints")
local Icon = require("./Icon")
local Label = require("./Label")
local New = require("../New")
local Props = require("../Props")
local Shape = require("./Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local TouchButtons = require("../TouchButtons")
local Vide = require(ReplicatedStorage.Packages.Vide)

export type Props = {
	-- An action from input/Actions.
	action: string | () -> string?,
	size: number,
	-- Shown only on a gamepad: for an action whose key the keyboard hint doesn't show there.
	gamepadOnly: boolean?,
	-- For what is only up while its key works, such as Skip: the key stays on it while it leaves.
	still: boolean?,
	-- Shows one of the round buttons there are by touch with a part in hand, too: for a line that says to press it.
	round: boolean?,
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

-- What the keycap says: "F", "Ctrl+Z".
local function capText(binding: Actions.Binding): string
	local key = keyName(binding.key)
	if binding.modifier then
		return Text.fill(Strings.keys.combo, { modifier = keyName(binding.modifier), key = key })
	end
	return key
end

return function(props: Props): any
	local size = props.size
	-- Kept as things change, so that a hint doesn't draw again for what makes no difference to it.
	local binding = Vide.derive(function(): Actions.Binding?
		local action = if type(props.action) == "function" then props.action() else props.action
		local mode = Store.inputMode()
		if action == nil or (props.gamepadOnly and mode ~= "gamepad") then
			return nil
		elseif props.still then
			local entry = Actions.find(action)
			return if mode == "gamepad" then entry.gamepad[1] elseif mode == "mouse" then entry.keyboard[1] else nil
		end
		return Hints.binding(action)
	end)
	local function isPad(): boolean
		return Store.inputMode() == "gamepad"
	end

	-- The round button to show, if any.
	local function round(): string?
		local action = if type(props.action) == "function" then props.action() else props.action
		return if props.round and action and Hints.ROUND[action] and Hints.isHolding() then action else nil
	end

	-- The button's picture, after the one held with it, if any.
	local function image(index: number): any
		local function key(): Enum.KeyCode?
			local current = binding()
			if current == nil or not isPad() then
				return nil
			end
			return if index == 1 then current.modifier else current.key
		end
		return New("ImageLabel")({
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1,
			Image = function()
				local current = key()
				return if current then UserInputService:GetImageForKeyCode(current) else ""
			end,
			Visible = function()
				return key() ~= nil
			end,
			LayoutOrder = index,
		})
	end

	local visible = props.Visible
	local hint = Props.forward(props, {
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
				return binding() ~= nil and not isPad()
			end,
			Shape.corner(size * 0.3),
			Shape.fill(Theme.fills.white),
			Shape.outline(2),
			New("UIListLayout")({ HorizontalAlignment = Enum.HorizontalAlignment.Center }),
			New("UIPadding")({ PaddingLeft = UDim.new(0, size * 0.24), PaddingRight = UDim.new(0, size * 0.24) }),
			Label({
				Text = function()
					local current = binding()
					return if current and not isPad() then capText(current) else ""
				end,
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
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			image(1),
			image(2),
			Visible = function()
				return binding() ~= nil and isPad()
			end,
		}),
	})
	if props.round then
		table.insert(
			hint,
			New("Frame")({
				Name = "Round",
				Size = UDim2.fromOffset(size, size),
				BackgroundColor3 = Theme.colors.white,
				Visible = function()
					return round() ~= nil
				end,
				Shape.corner(size / 2),
				Shape.fill(function()
					return TouchButtons[round() or "Place"].fill
				end),
				Shape.outline(2),
				Icon({
					name = function()
						return TouchButtons[round() or "Place"].icon
					end,
					size = size * 0.75,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
				}),
			})
		)
	end
	hint.Visible = function()
		if binding() == nil and round() == nil then
			return false
		end
		return if type(visible) == "function" then visible() else visible ~= false
	end
	return New("Frame")(hint)
end
