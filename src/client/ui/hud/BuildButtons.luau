--!strict
--# selene: allow(mixed_table)
-- The hammer button that starts and ends build mode, and on touch the buttons that place or cancel. On touch they fan
-- around Roblox's jump button.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Anchors = require("../Anchors")
local HudLayout = require("../HudLayout")
local IconButton = require("../components/IconButton")
local Input = require("../../input/Input")
local KeyHint = require("../components/KeyHint")
local Motion = require("../Motion")
local New = require("../New")
local Placed = require("./Placed")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../Theme")
local Viewport = require("../Viewport")

export type Props = {
	compact: boolean,
}

local BuildButtons = {}

-- The hammer's size.
function BuildButtons.size(compact: boolean): number
	return HudLayout.of(compact).hammer
end

-- Whether there's something to place or cancel by touch.
function BuildButtons.holding(): boolean
	return Store.inputMode() == "touch"
		and Store.buildActive()
		and (Store.buildPart() ~= nil or Store.buildCarry() ~= nil)
end

function BuildButtons.View(props: Props): any
	local size = BuildButtons.size(props.compact)
	local small = HudLayout.of(props.compact).hands
	local holding = BuildButtons.holding

	-- The middle of a button: see HudLayout.beside.
	local function beside(column: number, row: number): UDim2
		local screen = Viewport.size()
		return UDim2.fromOffset(HudLayout.beside(props.compact, screen.X, screen.Y, Placed.jump(), column, row))
	end

	local function touchButton(action: string, icon: string, fill: Theme.Fill): any
		local spot = HudLayout.HANDS[action]
		return New("Frame")({
			Name = action,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = function()
				return beside(spot[1], spot[2])
			end,
			Size = UDim2.fromOffset(small, small),
			Visible = Motion.linger(holding, Theme.motion.panelOut.Time),
			New("UIScale")({
				Motion.animate({
					Scale = function()
						return if holding() then 1 else 0
					end,
				}, function()
					return if holding() then Theme.motion.panelIn else Theme.motion.panelOut
				end),
			}),
			IconButton({
				icon = icon,
				size = small,
				radius = small / 2,
				fill = fill,
				modifier = Anchors.set(string.lower(action)),
				onActivated = function()
					Input.press(action)
				end,
			}),
		})
	end

	return {
		IconButton({
			Name = "BuildButton",
			size = size,
			icon = "hammer",
			label = function()
				return if Store.buildActive() then Strings.build.done else Strings.hud.buildButton
			end,
			labelSize = if props.compact then 17 else 23,
			fill = function()
				return if Store.buildActive() then Theme.fills.green else Theme.fills.orange
			end,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = function()
				return beside(1, 0)
			end,
			modifier = Anchors.set("build"),
			onActivated = function()
				Input.press("ToggleBuild")
			end,
			-- Elsewhere the toolbar's button is near enough.
			Visible = function()
				return Store.inputMode() == "touch" or not Store.buildActive()
			end,
			KeyHint({
				action = "ToggleBuild",
				size = 28,
				Position = UDim2.fromOffset(-8, -8),
				ZIndex = 6,
			}),
		}),
		touchButton("Place", "check", Theme.fills.green),
		touchButton("Cancel", "cross", Theme.fills.red),
		touchButton("Rotate", "rotate", Theme.fills.blue),
	}
end

return BuildButtons
