--!strict
--# selene: allow(mixed_table)
-- The base of every button: a chunky face on a darker lip. It sinks and squashes when pressed, swells on hover, gets
-- an outline when selected with a gamepad, and can have a tooltip. Children go on the face. With `onHold`, holding it
-- down does that again and again, faster and faster, with any mouse button, touch or gamepad button. By touch, one drawn
-- too small for a finger takes touches over 44 by 44 points: see TouchArea.
--   Pressable { fill = Theme.fills.green, onActivated = fn, Size = ..., children... }

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Motion = require("../Motion")
local New = require("../New")
local Props = require("../Props")
local Selection = require("./Selection")
local Shape = require("./Shape")
local Theme = require("../Theme")
local Tooltip = require("./Tooltip")
local TouchArea = require("./TouchArea")
local Vide = require(ReplicatedStorage.Packages.Vide)

export type Props = {
	onActivated: () -> (),
	-- Called over and over while it's held down, until it returns false. A hold doesn't also activate it.
	onHold: (() -> boolean)?,
	fill: (Theme.Fill | () -> Theme.Fill)?,
	radius: number?,
	stroke: number?,
	strokeColor: (Color3 | () -> Color3)?,
	-- How far the face stands up. 0 for flat.
	lip: number?,
	disabled: (() -> boolean)?,
	-- Called when it's pressed while disabled, to say why it is.
	onRefused: (() -> ())?,
	-- Draws the eye to the button while true.
	breathe: (() -> boolean)?,
	-- Never grows, shrinks or breathes: its face only sinks while it is pressed. For buttons that are used over and
	-- over, such as the build bar's.
	still: boolean?,
	-- Flat while true, with no shine and no light edge, so that it draws the eye less than the buttons beside it.
	plain: (() -> boolean)?,
	tooltip: (string | () -> string?)?,
	-- For the button itself rather than its face, such as a Vide action.
	modifier: any,
	[any]: any,
}

local PRESSED = 0.92
local HOVERED = 1.05

-- How long it's held before it starts repeating, the first gap and the shortest, and how much shorter each gap gets.
local HOLD_SECONDS = 0.4
local FIRST_GAP = 0.25
local LEAST_GAP = 0.1
local QUICKER = 0.82

-- How soon after a press begins the same one can be heard of again.
local SAME_PRESS_SECONDS = 0.05

local PRESSES: { [Enum.UserInputType]: boolean } = {
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.Touch] = true,
	[Enum.UserInputType.Gamepad1] = true,
}

local function isPress(input: InputObject): boolean
	if input.UserInputType == Enum.UserInputType.Gamepad1 then
		return input.KeyCode == Enum.KeyCode.ButtonA
	end
	return PRESSES[input.UserInputType] == true
end

-- Calls `step` while the press that began with `input` stays down. Says whether it called it at all.
local function repeatWhileHeld(input: InputObject, step: () -> boolean, disabled: () -> boolean, onFirst: () -> ())
	local held = true
	local ended
	ended = UserInputService.InputEnded:Connect(function(other: InputObject)
		if other.UserInputType == input.UserInputType and other.KeyCode == input.KeyCode then
			held = false
			ended:Disconnect()
		end
	end)
	task.wait(HOLD_SECONDS)
	local gap = FIRST_GAP
	local isFirst = true
	while held and not disabled() do
		if isFirst then
			isFirst = false
			onFirst()
		end
		if not step() then
			break
		end
		task.wait(gap)
		gap = math.max(LEAST_GAP, gap * QUICKER)
	end
	if held then
		ended:Disconnect()
	end
end

return function(props: Props): any
	local radius = props.radius or Theme.radius.medium
	local lip = props.lip or 6
	local baseFill: any = props.fill or Theme.fills.blue
	local state = Vide.source(Enum.GuiState.Idle)
	-- The same for the area round it that takes touches.
	local areaState = Vide.source(Enum.GuiState.Idle)

	local function disabled(): boolean
		return props.disabled ~= nil and props.disabled()
	end

	local function fill(): Theme.Fill
		if disabled() then
			return Theme.fills.disabled
		end
		return if type(baseFill) == "function" then baseFill() else baseFill
	end

	local function isDown(): boolean
		return state() == Enum.GuiState.Press or areaState() == Enum.GuiState.Press
	end

	local function pressed(): boolean
		return isDown() and not disabled()
	end

	local function hovered(): boolean
		return state() == Enum.GuiState.Hover and not disabled()
	end

	-- The press that last began, and when.
	local press: InputObject?, pressedAt = nil, -math.huge

	-- Set when a hold has done its thing, so that letting go doesn't do it once more.
	local didHold = false

	local function info(): TweenInfo
		return if isDown() then Theme.motion.press else Theme.motion.release
	end

	local function activate()
		if didHold then
			didHold = false
		elseif not disabled() then
			props.onActivated()
		elseif props.onRefused then
			props.onRefused()
		end
	end

	local function began(input: InputObject)
		-- The button and the area that takes touches lie over each other, and one press can reach them both.
		local now = os.clock()
		if input == press and now - pressedAt < SAME_PRESS_SECONDS then
			return
		end
		press, pressedAt = input, now
		local onHold = props.onHold
		if onHold and isPress(input) and not disabled() then
			didHold = false
			task.spawn(repeatWhileHeld, input, onHold, disabled, function()
				didHold = true
			end)
		end
	end

	return New("TextButton")(Props.forward(props, {
		Name = "Button",
		BackgroundTransparency = 1,
		Text = "",

		Activated = activate,
		InputBegan = began,

		Vide.changed("GuiState", state),
		Tooltip.attach(props.tooltip),
		Selection(radius),
		TouchArea.attach({ onActivated = activate, onBegan = began, onState = areaState }),
		props.modifier,

		New("Frame")({
			Name = "Body",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,

			New("UIScale")({
				-- tools/studio/align.luau reads "Squash" as a face that swells under the pointer.
				Name = if props.still then "Still" else "Squash",
				if props.still
					then nil
					else Motion.animate({
						Scale = function()
							return if pressed() then PRESSED elseif hovered() then HOVERED else 1
						end,
					}, info),
			}),

			New("Frame")({
				Name = "Breathing",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,

				if props.breathe and not props.still
					then New("UIScale")({ Motion.breathe(props.breathe, 1.05) })
					else nil,

				New("Frame")({
					Name = "Lip",
					Size = UDim2.fromScale(1, 1),
					BackgroundColor3 = function()
						return fill().lip
					end,
					Shape.corner(radius),
					Shape.outline(props.stroke or Theme.stroke.thick, props.strokeColor),
				}),

				New("Frame")({
					Name = "Face",
					ZIndex = 2,
					Size = UDim2.new(1, 0, 1, -lip),
					BackgroundColor3 = Theme.colors.white,
					Motion.animate({
						Position = function()
							return UDim2.fromOffset(0, if pressed() then math.floor(lip * 0.7) else 0)
						end,
					}, info),
					Shape.corner(radius),
					Shape.fill(fill),
					New("Frame")({
						Name = "Shine",
						-- Where the bevel is by itself: over the face and under what is on it.
						ZIndex = 5,
						BackgroundTransparency = 1,
						Size = UDim2.fromScale(1, 1),
						Visible = function()
							return props.plain == nil or not props.plain()
						end,
						Shape.gloss(radius),
						Shape.bevel(radius),
					}),

					New("Frame")({
						Name = "Content",
						-- Above the bevel.
						ZIndex = 6,
						BackgroundTransparency = 1,
						Size = UDim2.fromScale(1, 1),
						Props.children(props),
					}),
				}),
			}),
		}),
	}))
end
