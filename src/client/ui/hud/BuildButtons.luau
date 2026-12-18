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
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../Theme")
local Viewport = require("../Viewport")

export type Props = {
	compact: boolean,
	-- Gap to the edge of the screen.
	margin: number,
}

local BuildButtons = {}

-- The hammer's size.
function BuildButtons.size(compact: boolean): number
	return HudLayout.of(compact).hammer
end

function BuildButtons.View(props: Props): any
	local size = BuildButtons.size(props.compact)
	local small = math.floor(size * 0.94)
	local gap = if props.compact then 10 else 16

	-- The middle of a button. `column` 1 is left of the jump button, and `row` 1 is above it and 2 above that.
	local function beside(column: number, row: number): UDim2
		local jump = Viewport.jumpButton()
		if jump == nil then
			return UDim2.new(1, -props.margin - size / 2, 1, -props.margin - size / 2)
		end
		local x = if column == 1 then jump.left - gap - size / 2 else jump.left + jump.width / 2
		local y = if row == 0 then jump.top + jump.height / 2 else jump.top - (gap + small) * row + small / 2
		return UDim2.fromOffset(x, y)
	end

	-- Whether there's something to place or cancel.
	local function holding(): boolean
		return Store.inputMode() == "touch"
			and Store.buildActive()
			and (Store.buildPart() ~= nil or Store.buildCarry() ~= nil)
	end

	local function touchButton(action: string, icon: string, fill: Theme.Fill, column: number, row: number): any
		return New("Frame")({
			Name = action,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = function()
				return beside(column, row)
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
		touchButton("Place", "check", Theme.fills.green, 0, 1),
		touchButton("Cancel", "cross", Theme.fills.red, 1, 1),
		touchButton("Rotate", "rotate", Theme.fills.blue, 0, 2),
	}
end

return BuildButtons
